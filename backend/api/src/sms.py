"""Pluggable SMS delivery for OTP codes.

The OTP is generated + hashed + stored in ``auth.py``; this module is only the
*delivery* seam. Backends:

* ``MockSmsSender`` — logs a masked phone (and the OTP only outside production),
  reproducing the historical ``MOCK SMS: …`` behavior. Default in dev/test.
* ``Msg91SmsSender`` — India-first real delivery via MSG91's flow API (DLT
  sender ID + approved template). Primary production provider.
* ``TwilioSmsSender`` — second provider, to show a new backend slots in without
  touching callers.

``get_sms_sender()`` selects by ``SMS_PROVIDER`` (``mock`` default) and is used
as a FastAPI dependency so tests can inject a fake via ``app.dependency_overrides``.

PHI/security: never log the OTP in production; always mask phone numbers; a send
failure surfaces a single generic error (identical for every phone) so it can't
be used to probe which numbers exist.
"""
from __future__ import annotations

import logging
import os
import re
from abc import ABC, abstractmethod

import httpx

logger = logging.getLogger(__name__)

DEFAULT_TIMEOUT_SECONDS = 10.0


class SmsSendError(Exception):
    """Raised when a provider fails to accept an OTP for delivery."""


def mask_phone(phone: str | None) -> str:
    """Redact a phone number for logs, keeping only the last 2 digits."""
    if not phone:
        return "<none>"
    return "*" * max(len(phone) - 2, 0) + phone[-2:]


def _timeout() -> float:
    try:
        return float(os.getenv("SMS_TIMEOUT_SECONDS", DEFAULT_TIMEOUT_SECONDS))
    except ValueError:
        return DEFAULT_TIMEOUT_SECONDS


def _digits(phone: str) -> str:
    """Bare digits (drop ``+``/spaces); providers want a country-coded MSISDN."""
    return re.sub(r"\D", "", phone or "")


class SmsSender(ABC):
    """Delivers a one-time passcode to a phone number."""

    @abstractmethod
    async def send_otp(self, phone: str, otp: str) -> None:
        """Send ``otp`` to ``phone``; raise ``SmsSendError`` on failure."""

    async def send_template(self, phone: str, template: str, params: dict[str, str]) -> None:
        """Send a generic templated SMS (not the OTP flow) — business
        notifications (appointment reminders, invoice/payment, report-ready),
        not OTP delivery.

        Concrete, not abstract: most senders here predate this and only ever
        needed ``send_otp``. The default rejects rather than silently
        no-op-ing, so a caller relying on this finds out immediately that the
        configured sender doesn't support it. Override where the provider
        genuinely can (see ``Msg91SmsSender``).
        """
        raise SmsSendError(f"{type(self).__name__} does not support templated SMS sends")


class MockSmsSender(SmsSender):
    """Dev/test sender — logs instead of hitting a network. Never raises."""

    async def send_otp(self, phone: str, otp: str) -> None:
        masked = mask_phone(phone)
        if os.getenv("ENV") != "production":
            logger.info("MOCK SMS: OTP for %s is %s", masked, otp)
        else:
            # Defense in depth: never print an OTP in production, even on mock.
            logger.info("MOCK SMS: OTP for %s [suppressed in production]", masked)

    async def send_template(self, phone: str, template: str, params: dict[str, str]) -> None:
        masked = mask_phone(phone)
        # Template name only — never the rendered params (PII: amounts, names).
        logger.info("MOCK SMS: template=%s to=%s", template, masked)


class Msg91SmsSender(SmsSender):
    """MSG91 flow API (v5). Requires a DLT-registered sender ID + template.

    The template must expose a variable (default ``OTP``, override with
    ``MSG91_OTP_VAR``) that carries the code.
    """

    API_URL = "https://control.msg91.com/api/v5/flow/"

    def __init__(
        self,
        *,
        auth_key: str | None = None,
        sender_id: str | None = None,
        template_id: str | None = None,
        otp_var: str | None = None,
        timeout: float | None = None,
    ) -> None:
        self.auth_key = auth_key or os.getenv("MSG91_AUTH_KEY")
        self.sender_id = sender_id or os.getenv("MSG91_SENDER_ID")
        self.template_id = template_id or os.getenv("MSG91_TEMPLATE_ID")
        self.otp_var = otp_var or os.getenv("MSG91_OTP_VAR", "OTP")
        self.timeout = timeout or _timeout()

    async def send_otp(self, phone: str, otp: str) -> None:
        if not (self.auth_key and self.sender_id and self.template_id):
            raise SmsSendError("MSG91 sender is not fully configured")
        payload = {
            "template_id": self.template_id,
            "sender": self.sender_id,
            "short_url": "0",
            "recipients": [{"mobiles": _digits(phone), self.otp_var: otp}],
        }
        headers = {
            "authkey": self.auth_key,
            "Content-Type": "application/json",
            "accept": "application/json",
        }
        try:
            async with httpx.AsyncClient(timeout=self.timeout) as client:
                resp = await client.post(self.API_URL, json=payload, headers=headers)
        except httpx.HTTPError as exc:
            raise SmsSendError("MSG91 request failed") from exc
        if resp.status_code >= 400:
            # Do not include the response body — it can echo the recipient number.
            raise SmsSendError(f"MSG91 send rejected: HTTP {resp.status_code}")

    async def send_template(self, phone: str, template: str, params: dict[str, str]) -> None:
        """Send a business-notification SMS via the same flow API.

        ``template`` here is a **DLT-approved template_id for this specific
        event** (appointment reminder / invoice / payment / report-ready),
        configured per event — a different template_id than the OTP one.
        Indian telecom regulation (DLT) requires a registered template for
        any commercial SMS, not just OTP, so this has the same real-world
        prerequisite as WhatsApp's template approval.
        """
        if not (self.auth_key and self.sender_id):
            raise SmsSendError("MSG91 sender is not fully configured")
        payload = {
            "template_id": template,
            "sender": self.sender_id,
            "short_url": "0",
            "recipients": [{"mobiles": _digits(phone), **{k: str(v) for k, v in params.items()}}],
        }
        headers = {
            "authkey": self.auth_key,
            "Content-Type": "application/json",
            "accept": "application/json",
        }
        try:
            async with httpx.AsyncClient(timeout=self.timeout) as client:
                resp = await client.post(self.API_URL, json=payload, headers=headers)
        except httpx.HTTPError as exc:
            raise SmsSendError("MSG91 request failed") from exc
        if resp.status_code >= 400:
            raise SmsSendError(f"MSG91 send rejected: HTTP {resp.status_code}")


class TwilioSmsSender(SmsSender):
    """Twilio Messages API — a second provider (kept minimal)."""

    def __init__(
        self,
        *,
        account_sid: str | None = None,
        auth_token: str | None = None,
        from_number: str | None = None,
        timeout: float | None = None,
    ) -> None:
        self.account_sid = account_sid or os.getenv("TWILIO_ACCOUNT_SID")
        self.auth_token = auth_token or os.getenv("TWILIO_AUTH_TOKEN")
        self.from_number = from_number or os.getenv("TWILIO_FROM")
        self.timeout = timeout or _timeout()

    async def send_otp(self, phone: str, otp: str) -> None:
        if not (self.account_sid and self.auth_token and self.from_number):
            raise SmsSendError("Twilio sender is not fully configured")
        url = f"https://api.twilio.com/2010-04-01/Accounts/{self.account_sid}/Messages.json"
        data = {
            "To": phone,
            "From": self.from_number,
            "Body": f"Your PulseDesk OTP is {otp}. It expires in 5 minutes.",
        }
        try:
            async with httpx.AsyncClient(timeout=self.timeout) as client:
                resp = await client.post(url, data=data, auth=(self.account_sid, self.auth_token))
        except httpx.HTTPError as exc:
            raise SmsSendError("Twilio request failed") from exc
        if resp.status_code >= 400:
            raise SmsSendError(f"Twilio send rejected: HTTP {resp.status_code}")


# Providers that count as "real" delivery (used by the prod fail-fast check).
REAL_SMS_PROVIDERS = ("msg91", "twilio")


def get_sms_sender() -> SmsSender:
    """FastAPI dependency: the configured SMS sender (``SMS_PROVIDER``).

    ``mock`` (default) in dev/test; ``msg91``/``twilio`` for real delivery.
    Unknown values fall back to the mock in dev — production refuses to start
    without a real provider (see ``validate_production_config``).
    """
    provider = os.getenv("SMS_PROVIDER", "mock").lower()
    if provider == "msg91":
        return Msg91SmsSender()
    if provider == "twilio":
        return TwilioSmsSender()
    return MockSmsSender()
