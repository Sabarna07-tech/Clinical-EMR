"""Multi-channel notification dispatch.

Fans a business event (appointment confirmed, a reminder falling due, an
invoice issued, a payment received, a report becoming ready) out to every
channel the patient is eligible for:

* **In-app** (``NotificationMessage``) — always, added to the same DB session
  as the triggering request so it commits atomically with it.
* **WhatsApp** and/or **SMS** — per ``WHATSAPP_ENABLED`` and the patient's own
  preference/opt-out (stored in the existing ``privacy_settings`` JSON column
  — no new migration).

A channel failure (network error, missing config, rejected send) is caught
and logged with a masked phone — it must never break the request that
triggered it (a WhatsApp outage should not fail a booking or a payment).
"""
from __future__ import annotations

import asyncio
import logging
import os
from dataclasses import dataclass

from sqlalchemy.ext.asyncio import AsyncSession

from .messaging import MessageChannel, MessageSendError
from .models import NotificationMessage, Patient
from .sms import SmsSender, SmsSendError, mask_phone

logger = logging.getLogger(__name__)


@dataclass(frozen=True)
class NotificationEvent:
    key: str
    title: str
    # str.format template rendered against `context`.
    body_template: str
    # Default WhatsApp/SMS template identifier; overridable per-deployment via
    # WHATSAPP_TEMPLATE_<KEY> / MSG91_TEMPLATE_<KEY> env vars (real WhatsApp
    # templates must exactly match a Meta-approved name; real MSG91 templates
    # must match a DLT-approved template_id).
    default_template: str


EVENTS: dict[str, NotificationEvent] = {
    "appointment_confirmed": NotificationEvent(
        key="appointment_confirmed",
        title="Appointment confirmed",
        body_template="Your appointment on {appointment_date} at {appointment_time} is confirmed.",
        default_template="appointment_confirmed",
    ),
    "appointment_reminder": NotificationEvent(
        key="appointment_reminder",
        title="Reminder",
        body_template='Reminder: "{title}" is due on {due_date}.',
        default_template="appointment_reminder",
    ),
    "invoice_issued": NotificationEvent(
        key="invoice_issued",
        title="New invoice",
        body_template="A new invoice for ₹{total_amount} has been issued.",
        default_template="invoice_issued",
    ),
    "payment_received": NotificationEvent(
        key="payment_received",
        title="Payment received",
        body_template="We've received your payment of ₹{payment_amount}. Thank you.",
        default_template="payment_received",
    ),
    "report_ready": NotificationEvent(
        key="report_ready",
        title="Report ready",
        body_template='Your {report_type} report "{title}" is ready to view.',
        default_template="report_ready",
    ),
    "lab_result_ready": NotificationEvent(
        key="lab_result_ready",
        title="Lab result ready",
        body_template="Your lab result is ready to view.",
        default_template="lab_result_ready",
    ),
    "queue_token_called": NotificationEvent(
        key="queue_token_called",
        title="It's your turn",
        body_template="Your token #{token_number} has been called. Please proceed to the doctor's room.",
        default_template="queue_token_called",
    ),
}


def whatsapp_enabled() -> bool:
    return os.getenv("WHATSAPP_ENABLED", "false").strip().lower() in ("1", "true", "yes")


def _template_for(prefix: str, event_key: str, default: str) -> str:
    return os.getenv(f"{prefix}_TEMPLATE_{event_key.upper()}", default)


def patient_channels(patient: Patient) -> set[str]:
    """Which external channels this patient is eligible for, honoring opt-out.

    Read from the existing ``privacy_settings`` JSON column:

    * ``notification_opt_out: true`` suppresses every external channel
      (in-app notifications are unaffected — they always happen).
    * ``preferred_channel: "whatsapp" | "sms" | "both" | "none"`` picks which
      external channel(s) to use.

    With no explicit preference, defaults to WhatsApp when enabled (the
    higher-reach channel this feature adds), else SMS.
    """
    settings = patient.privacy_settings or {}
    if settings.get("notification_opt_out"):
        return set()

    preferred = settings.get("preferred_channel")
    if preferred == "none":
        return set()
    if preferred == "both":
        return {"whatsapp", "sms"}
    if preferred in ("whatsapp", "sms"):
        return {preferred}
    return {"whatsapp"} if whatsapp_enabled() else {"sms"}


async def _send_whatsapp(
    sender: MessageChannel,
    event: NotificationEvent,
    patient: Patient,
    context: dict[str, object],
) -> None:
    template = _template_for("WHATSAPP", event.key, event.default_template)
    try:
        await sender.send_template(
            patient.phone,
            template,
            {k: str(v) for k, v in context.items()},
            language=patient.preferred_language or "en",
        )
    except MessageSendError as exc:
        logger.error(
            "WhatsApp send failed for %s (event=%s): %s",
            mask_phone(patient.phone),
            event.key,
            exc,
        )
    except Exception:  # pragma: no cover - defense in depth
        logger.exception(
            "Unexpected WhatsApp send error for %s (event=%s)",
            mask_phone(patient.phone),
            event.key,
        )


async def _send_sms(
    sender: SmsSender,
    event: NotificationEvent,
    patient: Patient,
    context: dict[str, object],
) -> None:
    template = _template_for("MSG91", event.key, event.default_template)
    try:
        await sender.send_template(
            patient.phone, template, {k: str(v) for k, v in context.items()}
        )
    except SmsSendError as exc:
        logger.error(
            "SMS send failed for %s (event=%s): %s",
            mask_phone(patient.phone),
            event.key,
            exc,
        )
    except Exception:  # pragma: no cover - defense in depth
        logger.exception(
            "Unexpected SMS send error for %s (event=%s)",
            mask_phone(patient.phone),
            event.key,
        )


async def notify(
    db: AsyncSession,
    *,
    event: str,
    patient: Patient,
    context: dict[str, object],
    whatsapp_sender: MessageChannel,
    sms_sender: SmsSender,
) -> None:
    """Fan ``event`` out to in-app (always) + the patient's external channel(s).

    Never raises: a channel failure is caught and logged (masked) inside the
    per-channel helpers, so it can never break the request that triggered it.
    The in-app ``NotificationMessage`` is only added to ``db`` — the caller's
    own ``commit()`` covers it, same transaction as the triggering change.
    """
    spec = EVENTS[event]
    body = spec.body_template.format(**context)
    db.add(NotificationMessage(patient_id=patient.id, title=spec.title, body=body))

    channels = patient_channels(patient)
    if not channels:
        return

    sends = []
    if "whatsapp" in channels and whatsapp_enabled():
        sends.append(_send_whatsapp(whatsapp_sender, spec, patient, context))
    if "sms" in channels:
        sends.append(_send_sms(sms_sender, spec, patient, context))

    if sends:
        # Fan the external sends out concurrently rather than compounding
        # their timeouts sequentially when a patient prefers "both".
        await asyncio.gather(*sends)
