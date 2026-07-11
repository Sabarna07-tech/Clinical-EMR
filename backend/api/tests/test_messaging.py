"""WhatsApp channel delivery tests.

Covers the pluggable channel: provider selection, mock logging (masked,
never rendered params), and that WhatsAppCloudSender refuses to send without
credentials. Mirrors test_sms.py's structure for the equivalent SMS channel.
"""
import asyncio
import logging
import sys
from pathlib import Path

import pytest

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.messaging import (
    MessageChannel,
    MessageSendError,
    MockWhatsAppSender,
    WhatsAppCloudSender,
    get_whatsapp_sender,
)
from src.sms import MockSmsSender, SmsSendError


# ── Provider selection & mock behavior (no network) ───────────────────────────

def test_get_whatsapp_sender_selects_provider(monkeypatch):
    monkeypatch.setenv("WHATSAPP_PROVIDER", "mock")
    assert isinstance(get_whatsapp_sender(), MockWhatsAppSender)
    monkeypatch.setenv("WHATSAPP_PROVIDER", "cloud")
    assert isinstance(get_whatsapp_sender(), WhatsAppCloudSender)
    monkeypatch.delenv("WHATSAPP_PROVIDER", raising=False)
    assert isinstance(get_whatsapp_sender(), MockWhatsAppSender)  # default


def test_mock_sender_logs_template_name_and_masked_phone_not_params(monkeypatch, caplog):
    with caplog.at_level(logging.INFO, logger="src.messaging"):
        asyncio.run(
            MockWhatsAppSender().send_template(
                "+15551234590",
                "appointment_confirmed",
                {"patient_name": "Jane Doe", "amount": "4999"},
                language="en",
            )
        )
    assert "MOCK WHATSAPP: template=appointment_confirmed" in caplog.text
    assert "**90" in caplog.text          # phone masked to last 2 digits
    assert "+15551234590" not in caplog.text
    assert "Jane Doe" not in caplog.text  # never log rendered params (PII)
    assert "4999" not in caplog.text


def test_cloud_sender_raises_without_credentials(monkeypatch):
    monkeypatch.delenv("WHATSAPP_TOKEN", raising=False)
    monkeypatch.delenv("WHATSAPP_PHONE_ID", raising=False)
    sender = WhatsAppCloudSender()
    with pytest.raises(MessageSendError):
        asyncio.run(sender.send_template("+15551234590", "appointment_confirmed", {}))


def test_mock_whatsapp_sender_is_a_message_channel():
    assert isinstance(MockWhatsAppSender(), MessageChannel)


# ── SmsSender.send_template extension (business-notification SMS) ────────────

def test_mock_sms_sender_supports_send_template(caplog):
    with caplog.at_level(logging.INFO, logger="src.sms"):
        asyncio.run(
            MockSmsSender().send_template(
                "+15551234590", "invoice_issued", {"amount": "4999"}
            )
        )
    assert "MOCK SMS: template=invoice_issued" in caplog.text
    assert "**90" in caplog.text
    assert "4999" not in caplog.text


def test_twilio_sender_send_template_is_not_supported():
    from src.sms import TwilioSmsSender

    with pytest.raises(SmsSendError):
        asyncio.run(TwilioSmsSender().send_template("+15551234590", "invoice_issued", {}))
