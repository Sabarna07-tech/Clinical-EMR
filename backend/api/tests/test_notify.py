"""Multi-channel notification dispatch tests.

Covers notify()'s fan-out (in-app always + WhatsApp/SMS per config and
patient preference), opt-out, preferred-channel selection, preferred-language
template selection, and that a channel failure is caught/logged and never
propagates. Also one router-level test proving a WhatsApp outage doesn't
break the HTTP request that triggered it.

Async code is driven via asyncio.run (no pytest-asyncio in this project),
mirroring test_sms.py.
"""
import asyncio
import logging
import sys
from datetime import date, timedelta
from pathlib import Path
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, select
from sqlalchemy.orm import sessionmaker
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.database import Base, get_db
from src.main import app
from src.messaging import MessageChannel, MessageSendError, get_whatsapp_sender
from src.models import Appointment, Clinic, ClinicStaff, NotificationMessage, Patient
from src.notify import notify
from src.security import create_access_token
from src.sms import SmsSendError, SmsSender, get_sms_sender

TEST_DB_PATH = "./test_notify.db"
TEST_DATABASE_URL = f"sqlite:///{TEST_DB_PATH}"

sync_engine = create_engine(TEST_DATABASE_URL, connect_args={"check_same_thread": False})
SyncSession = sessionmaker(autocommit=False, autoflush=False, bind=sync_engine)
async_engine = create_async_engine(
    TEST_DATABASE_URL.replace("sqlite:///", "sqlite+aiosqlite:///"), poolclass=NullPool
)
AsyncSessionLocal = async_sessionmaker(bind=async_engine, expire_on_commit=False)


async def _override_get_db():
    async with AsyncSessionLocal() as db:
        yield db


@pytest.fixture()
def notify_db():
    Base.metadata.drop_all(bind=sync_engine)
    Base.metadata.create_all(bind=sync_engine)
    yield
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=sync_engine)
    sync_engine.dispose()
    async_engine.sync_engine.dispose()
    if Path(TEST_DB_PATH).exists():
        try:
            Path(TEST_DB_PATH).unlink()
        except OSError:
            pass


def _make_patient(privacy_settings=None, preferred_language="en") -> Patient:
    # expire_on_commit=False: the returned object stays usable (plain column
    # reads only, no relationships) after the session that created it closes.
    Session = sessionmaker(autocommit=False, autoflush=False, bind=sync_engine, expire_on_commit=False)
    s = Session()
    clinic = Clinic(id=uuid4(), name="Notify Clinic")
    patient = Patient(
        id=uuid4(),
        clinic_id=clinic.id,
        name="Notify Patient",
        phone=f"+1777{uuid4().int % 10000000:07d}",
        preferred_language=preferred_language,
        privacy_settings=privacy_settings or {},
    )
    s.add_all([clinic, patient])
    s.commit()
    s.expunge(patient)
    s.close()
    return patient


class _CapturingWhatsApp(MessageChannel):
    def __init__(self) -> None:
        self.calls: list[tuple[str, str, dict, str]] = []

    async def send_template(self, to, template, params, *, language="en"):
        self.calls.append((to, template, dict(params), language))


class _RaisingWhatsApp(MessageChannel):
    async def send_template(self, to, template, params, *, language="en"):
        raise MessageSendError("provider unavailable")


class _UnexpectedlyRaisingWhatsApp(MessageChannel):
    async def send_template(self, to, template, params, *, language="en"):
        raise RuntimeError("boom")


class _CapturingSms(SmsSender):
    def __init__(self) -> None:
        self.calls: list[tuple[str, str, dict]] = []

    async def send_otp(self, phone, otp):  # pragma: no cover - unused here
        raise NotImplementedError

    async def send_template(self, phone, template, params):
        self.calls.append((phone, template, dict(params)))


class _RaisingSms(SmsSender):
    async def send_otp(self, phone, otp):  # pragma: no cover - unused here
        raise NotImplementedError

    async def send_template(self, phone, template, params):
        raise SmsSendError("provider unavailable")


async def _notified_messages(patient_id):
    async with AsyncSessionLocal() as db:
        rows = (
            await db.execute(select(NotificationMessage).filter(NotificationMessage.patient_id == patient_id))
        ).scalars().all()
        return rows


# ── Fan-out ────────────────────────────────────────────────────────────────

def test_notify_writes_in_app_and_calls_whatsapp(notify_db, monkeypatch):
    monkeypatch.setenv("WHATSAPP_ENABLED", "true")
    patient = _make_patient()
    whatsapp = _CapturingWhatsApp()
    sms = _CapturingSms()

    async def _do():
        async with AsyncSessionLocal() as db:
            await notify(
                db,
                event="invoice_issued",
                patient=patient,
                context={"total_amount": "499.00"},
                whatsapp_sender=whatsapp,
                sms_sender=sms,
            )
            await db.commit()

    asyncio.run(_do())

    rows = asyncio.run(_notified_messages(patient.id))
    assert len(rows) == 1
    assert rows[0].title == "New invoice"
    assert "499.00" in rows[0].body

    assert len(whatsapp.calls) == 1
    to, template, params, language = whatsapp.calls[0]
    assert to == patient.phone
    assert template == "invoice_issued"
    assert params == {"total_amount": "499.00"}
    assert language == "en"
    assert sms.calls == []  # WhatsApp is the default channel when enabled


def test_notify_defaults_to_sms_when_whatsapp_disabled(notify_db, monkeypatch):
    monkeypatch.delenv("WHATSAPP_ENABLED", raising=False)
    patient = _make_patient()
    whatsapp = _CapturingWhatsApp()
    sms = _CapturingSms()

    async def _do():
        async with AsyncSessionLocal() as db:
            await notify(
                db, event="report_ready", patient=patient,
                context={"report_type": "lab_report", "title": "CBC"},
                whatsapp_sender=whatsapp, sms_sender=sms,
            )
            await db.commit()

    asyncio.run(_do())

    assert whatsapp.calls == []
    assert len(sms.calls) == 1
    assert sms.calls[0][1] == "report_ready"


# ── Opt-out / preference ──────────────────────────────────────────────────

def test_notify_opt_out_suppresses_external_but_keeps_in_app(notify_db, monkeypatch):
    monkeypatch.setenv("WHATSAPP_ENABLED", "true")
    patient = _make_patient(privacy_settings={"notification_opt_out": True})
    whatsapp = _CapturingWhatsApp()
    sms = _CapturingSms()

    async def _do():
        async with AsyncSessionLocal() as db:
            await notify(
                db, event="payment_received", patient=patient,
                context={"payment_amount": "100.00"},
                whatsapp_sender=whatsapp, sms_sender=sms,
            )
            await db.commit()

    asyncio.run(_do())

    rows = asyncio.run(_notified_messages(patient.id))
    assert len(rows) == 1  # in-app still happens
    assert whatsapp.calls == []
    assert sms.calls == []


@pytest.mark.parametrize(
    "preferred_channel,expect_whatsapp,expect_sms",
    [
        ("whatsapp", True, False),
        ("sms", False, True),
        ("both", True, True),
        ("none", False, False),
    ],
)
def test_notify_respects_preferred_channel(
    notify_db, monkeypatch, preferred_channel, expect_whatsapp, expect_sms
):
    monkeypatch.setenv("WHATSAPP_ENABLED", "true")
    patient = _make_patient(privacy_settings={"preferred_channel": preferred_channel})
    whatsapp = _CapturingWhatsApp()
    sms = _CapturingSms()

    async def _do():
        async with AsyncSessionLocal() as db:
            await notify(
                db, event="appointment_confirmed", patient=patient,
                context={"appointment_date": "2026-08-01", "appointment_time": "10:00"},
                whatsapp_sender=whatsapp, sms_sender=sms,
            )
            await db.commit()

    asyncio.run(_do())

    assert (len(whatsapp.calls) == 1) is expect_whatsapp
    assert (len(sms.calls) == 1) is expect_sms


# ── Language selection ────────────────────────────────────────────────────

def test_notify_passes_patient_preferred_language_to_whatsapp(notify_db, monkeypatch):
    monkeypatch.setenv("WHATSAPP_ENABLED", "true")
    patient = _make_patient(preferred_language="hi")
    whatsapp = _CapturingWhatsApp()
    sms = _CapturingSms()

    async def _do():
        async with AsyncSessionLocal() as db:
            await notify(
                db, event="appointment_reminder", patient=patient,
                context={"title": "Follow-up", "due_date": "2026-08-01"},
                whatsapp_sender=whatsapp, sms_sender=sms,
            )
            await db.commit()

    asyncio.run(_do())

    assert whatsapp.calls[0][3] == "hi"


# ── Failure handling ───────────────────────────────────────────────────────

def test_notify_catches_whatsapp_send_failure_and_logs_masked(notify_db, monkeypatch, caplog):
    monkeypatch.setenv("WHATSAPP_ENABLED", "true")
    patient = _make_patient()
    sms = _CapturingSms()

    async def _do():
        async with AsyncSessionLocal() as db:
            with caplog.at_level(logging.ERROR, logger="src.notify"):
                await notify(
                    db, event="invoice_issued", patient=patient,
                    context={"total_amount": "999.00"},
                    whatsapp_sender=_RaisingWhatsApp(), sms_sender=sms,
                )
            await db.commit()  # never reached if notify() propagated

    asyncio.run(_do())  # must not raise

    rows = asyncio.run(_notified_messages(patient.id))
    assert len(rows) == 1  # in-app still recorded despite the WhatsApp failure
    assert "WhatsApp send failed" in caplog.text
    assert patient.phone not in caplog.text  # masked, not the raw number
    assert "999.00" not in caplog.text       # no rendered params in the log


def test_notify_catches_unexpected_whatsapp_exception(notify_db, monkeypatch):
    monkeypatch.setenv("WHATSAPP_ENABLED", "true")
    patient = _make_patient()
    sms = _CapturingSms()

    async def _do():
        async with AsyncSessionLocal() as db:
            await notify(
                db, event="invoice_issued", patient=patient,
                context={"total_amount": "10.00"},
                whatsapp_sender=_UnexpectedlyRaisingWhatsApp(), sms_sender=sms,
            )
            await db.commit()

    asyncio.run(_do())  # must not raise even for a non-MessageSendError


def test_notify_catches_sms_send_failure(notify_db, monkeypatch):
    monkeypatch.delenv("WHATSAPP_ENABLED", raising=False)
    patient = _make_patient()
    whatsapp = _CapturingWhatsApp()

    async def _do():
        async with AsyncSessionLocal() as db:
            await notify(
                db, event="report_ready", patient=patient,
                context={"report_type": "lab_report", "title": "CBC"},
                whatsapp_sender=whatsapp, sms_sender=_RaisingSms(),
            )
            await db.commit()

    asyncio.run(_do())  # must not raise


# ── Router-level: a WhatsApp outage doesn't break the triggering request ──

def test_appointment_approve_succeeds_despite_whatsapp_outage(notify_db):
    s = SyncSession()
    clinic = Clinic(id=uuid4(), name="Approve Clinic")
    doctor = ClinicStaff(
        id=uuid4(), clinic_id=clinic.id, phone=f"+1555{uuid4().int % 10000000:07d}",
        name="Dr. Approve", role="Doctor", is_active=True,
    )
    patient = Patient(id=uuid4(), clinic_id=clinic.id, name="Approve Patient", phone=f"+1888{uuid4().int % 10000000:07d}")
    appt = Appointment(
        id=uuid4(), clinic_id=clinic.id, patient_id=patient.id, doctor_id=doctor.id,
        appointment_date=date(2026, 8, 1), appointment_time="10:00", status="pending",
    )
    s.add_all([clinic, doctor, patient, appt])
    s.commit()
    appt_id = appt.id
    staff_token = create_access_token(
        data={"sub": str(doctor.id), "sub_type": "staff", "clinic_id": str(clinic.id)},
        expires_delta=timedelta(minutes=15),
    )
    s.close()

    app.dependency_overrides[get_db] = _override_get_db
    app.dependency_overrides[get_whatsapp_sender] = lambda: _RaisingWhatsApp()

    with TestClient(app) as client:
        resp = client.patch(
            f"/v1/appointments/{appt_id}/approve",
            headers={"Authorization": f"Bearer {staff_token}"},
        )

    assert resp.status_code == 200
    assert resp.json()["status"] == "approved"
