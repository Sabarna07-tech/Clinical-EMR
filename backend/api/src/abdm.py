"""ABDM gateway abstraction.  Real network calls are opt-in and sandbox-first."""
from __future__ import annotations
import os
from dataclasses import dataclass
from typing import Protocol
import httpx


class AbdmError(Exception): pass

@dataclass(frozen=True)
class AbhaProfile:
    abha_id: str
    abha_address: str | None = None

class AbdmGateway(Protocol):
    async def request_otp(self, *, patient_reference: str, channel: str) -> str: ...
    async def verify_otp(self, *, transaction_id: str, otp: str) -> AbhaProfile: ...
    async def link_care_context(self, *, abha_address: str, care_context_reference: str) -> str: ...

class MockAbdmClient:
    """Deterministic fake used whenever ABDM is disabled and by tests."""
    async def request_otp(self, *, patient_reference: str, channel: str) -> str:
        return f"mock-{channel}-{patient_reference[-4:]}"
    async def verify_otp(self, *, transaction_id: str, otp: str) -> AbhaProfile:
        if otp != "000000": raise AbdmError("ABHA OTP verification failed")
        suffix = transaction_id.rsplit("-", 1)[-1]
        return AbhaProfile(abha_id=f"91-0000-{suffix.zfill(4)}", abha_address=f"patient-{suffix}@abdm")
    async def link_care_context(self, *, abha_address: str, care_context_reference: str) -> str:
        return f"mock-link-{care_context_reference}"

class AbdmClient:
    """Minimal ABDM REST client; endpoint paths remain configurable for NHA changes."""
    def __init__(self, *, base_url: str, client_id: str, client_secret: str, timeout: float = 15):
        self.base_url, self.client_id, self.client_secret, self.timeout = base_url.rstrip("/"), client_id, client_secret, timeout
        self._token: str | None = None
    async def _access_token(self) -> str:
        if self._token: return self._token
        try:
            async with httpx.AsyncClient(timeout=self.timeout) as client:
                response = await client.post(f"{self.base_url}/v0.5/sessions", json={"clientId": self.client_id, "clientSecret": self.client_secret})
                response.raise_for_status(); self._token = response.json().get("accessToken")
        except httpx.HTTPError as exc: raise AbdmError("ABDM session unavailable") from exc
        if not self._token: raise AbdmError("ABDM session response was invalid")
        return self._token
    async def _post(self, path: str, payload: dict) -> dict:
        token = await self._access_token()
        try:
            async with httpx.AsyncClient(timeout=self.timeout) as client:
                response = await client.post(f"{self.base_url}{path}", json=payload, headers={"Authorization": f"Bearer {token}"})
                response.raise_for_status(); return response.json()
        except httpx.HTTPError as exc: raise AbdmError("ABDM gateway request failed") from exc
    async def request_otp(self, *, patient_reference: str, channel: str) -> str:
        data = await self._post("/v1/abha/otp/request", {"identifier": patient_reference, "channel": channel})
        txn = data.get("txnId") or data.get("transactionId")
        if not txn: raise AbdmError("ABDM OTP response was invalid")
        return txn
    async def verify_otp(self, *, transaction_id: str, otp: str) -> AbhaProfile:
        data = await self._post("/v1/abha/otp/verify", {"txnId": transaction_id, "otp": otp})
        abha_id = data.get("abhaNumber") or data.get("abha_id")
        if not abha_id: raise AbdmError("ABDM did not return an ABHA number")
        return AbhaProfile(abha_id=abha_id, abha_address=data.get("abhaAddress") or data.get("abha_address"))
    async def link_care_context(self, *, abha_address: str, care_context_reference: str) -> str:
        data = await self._post("/v0.5/links/link", {"patient": {"id": abha_address}, "careContexts": [{"referenceNumber": care_context_reference}]})
        return str(data.get("linkRefNumber") or care_context_reference)

def abdm_enabled(env: dict | None = None) -> bool:
    return (env or os.environ).get("ABDM_ENABLED", "false").lower() in {"1", "true", "yes"}
def get_abdm_client() -> AbdmGateway:
    if not abdm_enabled(): return MockAbdmClient()
    return AbdmClient(base_url=os.getenv("ABDM_BASE_URL", "https://dev.abdm.gov.in"), client_id=os.environ["ABDM_CLIENT_ID"], client_secret=os.environ["ABDM_CLIENT_SECRET"])
