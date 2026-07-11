"""Pluggable WhatsApp delivery for business notifications (appointment
reminders, invoice/payment messages, report-ready alerts).

Mirrors ``sms.py``'s shape deliberately — same pattern, a different channel:

* ``MockWhatsAppSender`` — logs a masked phone + template name, never hits a
  network. Default in dev/test.
* ``WhatsAppCloudSender`` — WhatsApp Cloud API (Meta Graph API), the primary
  production provider. Structured so a BSP (MSG91/Gupshup WhatsApp) can slot
  in later as another ``MessageChannel`` implementation without touching
  callers — see ``get_whatsapp_sender()``.

WhatsApp Business requires **pre-approved message templates** and a
registered WhatsApp Business Account (WABA) — a human setup step (Meta
Business Manager), not something this code provisions. See
docs/WHATSAPP_SETUP.md for that checklist.

``get_whatsapp_sender()`` selects by ``WHATSAPP_PROVIDER`` (``mock`` default)
and is used as a FastAPI dependency so tests can inject a fake via
``app.dependency_overrides``, exactly like ``get_sms_sender``.

PHI/security: never log rendered template parameters (they can carry patient
names, amounts, report titles) — only the template *name* and a masked phone.
"""
from __future__ import annotations

import logging
import os
from abc import ABC, abstractmethod

import httpx

from .sms import mask_phone, _digits

logger = logging.getLogger(__name__)

DEFAULT_TIMEOUT_SECONDS = 10.0


class MessageSendError(Exception):
    """Raised when a channel fails to accept a templated message for delivery."""


def _timeout() -> float:
    try:
        return float(os.getenv("WHATSAPP_TIMEOUT_SECONDS", DEFAULT_TIMEOUT_SECONDS))
    except ValueError:
        return DEFAULT_TIMEOUT_SECONDS


class MessageChannel(ABC):
    """Delivers a pre-approved template message to a phone number."""

    @abstractmethod
    async def send_template(
        self,
        to: str,
        template: str,
        params: dict[str, str],
        *,
        language: str = "en",
    ) -> None:
        """Send ``template`` (rendered with ``params``) to ``to``.

        ``language`` selects the approved localized version of the template
        (WhatsApp Cloud API templates share one ``name`` across languages,
        distinguished by a language code). Raise ``MessageSendError`` on
        failure.
        """


class MockWhatsAppSender(MessageChannel):
    """Dev/test sender — logs instead of hitting a network. Never raises."""

    async def send_template(
        self,
        to: str,
        template: str,
        params: dict[str, str],
        *,
        language: str = "en",
    ) -> None:
        masked = mask_phone(to)
        # Log the template name + language only — never the rendered params.
        logger.info(
            "MOCK WHATSAPP: template=%s language=%s to=%s", template, language, masked
        )


class WhatsAppCloudSender(MessageChannel):
    """WhatsApp Cloud API (Meta Graph API) — primary production provider.

    Requires a Meta-approved message template and a registered WhatsApp
    Business Account (WABA); both are human setup steps this code cannot
    perform (see docs/WHATSAPP_SETUP.md).
    """

    def __init__(
        self,
        *,
        token: str | None = None,
        phone_number_id: str | None = None,
        api_version: str | None = None,
        timeout: float | None = None,
    ) -> None:
        self.token = token or os.getenv("WHATSAPP_TOKEN")
        self.phone_number_id = phone_number_id or os.getenv("WHATSAPP_PHONE_ID")
        self.api_version = api_version or os.getenv("WHATSAPP_API_VERSION", "v21.0")
        self.timeout = timeout or _timeout()

    @property
    def _url(self) -> str:
        return f"https://graph.facebook.com/{self.api_version}/{self.phone_number_id}/messages"

    async def send_template(
        self,
        to: str,
        template: str,
        params: dict[str, str],
        *,
        language: str = "en",
    ) -> None:
        if not (self.token and self.phone_number_id):
            raise MessageSendError("WhatsApp Cloud sender is not fully configured")

        components = []
        if params:
            components.append(
                {
                    "type": "body",
                    "parameters": [
                        {"type": "text", "text": str(value)} for value in params.values()
                    ],
                }
            )
        payload = {
            "messaging_product": "whatsapp",
            "to": _digits(to),
            "type": "template",
            "template": {
                "name": template,
                "language": {"code": language},
                "components": components,
            },
        }
        headers = {
            "Authorization": f"Bearer {self.token}",
            "Content-Type": "application/json",
        }
        try:
            async with httpx.AsyncClient(timeout=self.timeout) as client:
                resp = await client.post(self._url, json=payload, headers=headers)
        except httpx.HTTPError as exc:
            raise MessageSendError("WhatsApp Cloud request failed") from exc
        if resp.status_code >= 400:
            # Never include the response body — it can echo the recipient
            # number or rendered params back.
            raise MessageSendError(f"WhatsApp Cloud send rejected: HTTP {resp.status_code}")


# Providers that count as "real" delivery (used by the prod fail-fast check).
# Only "cloud" is implemented today; a BSP (msg91_whatsapp / gupshup) slots in
# here as a new MessageChannel + an entry in this tuple + get_whatsapp_sender.
REAL_WHATSAPP_PROVIDERS = ("cloud",)


def get_whatsapp_sender() -> MessageChannel:
    """FastAPI dependency: the configured WhatsApp sender (``WHATSAPP_PROVIDER``).

    ``mock`` (default) in dev/test; ``cloud`` for real delivery via the
    WhatsApp Cloud API. Unknown values fall back to the mock in dev —
    production refuses to start with ``WHATSAPP_ENABLED=true`` and no real
    provider (see ``validate_production_config``).
    """
    provider = os.getenv("WHATSAPP_PROVIDER", "mock").lower()
    if provider == "cloud":
        return WhatsAppCloudSender()
    return MockWhatsAppSender()
