"""Telehealth WebRTC signaling WebSocket authorization tests.

The signaling room must be limited to the session's two parties — the assigned
doctor and the patient — within the session's clinic. Everyone else is closed
before ``accept()``. Relay between the two authorized peers still works, and the
``from`` field is the authenticated role (never client-supplied).

Mirrors the hardened ambulance ``test_track_ws_*`` tests.
"""
import sys
from datetime import timedelta
from pathlib import Path
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.database import Base, get_db
from src.main import app
from src.security import create_access_token
from src.models import Clinic, ClinicStaff, Patient, TeleconsultSession

TEST_DB_PATH = "./test_telehealth_ws.db"
sync_engine = create_engine(f"sqlite:///{TEST_DB_PATH}", connect_args={"check_same_thread": False})
SyncSession = sessionmaker(bind=sync_engine)
async_engine = create_async_engine(f"sqlite+aiosqlite:///{TEST_DB_PATH}", poolclass=NullPool)
AsyncSession = async_sessionmaker(bind=async_engine, expire_on_commit=False)

client = TestClient(app)


async def _override_get_db():
    async with AsyncSession() as db:
        yield db


def _token(sub, sub_type, clinic_id):
    return create_access_token(
        {"sub": str(sub), "sub_type": sub_type, "clinic_id": str(clinic_id)},
        expires_delta=timedelta(minutes=15),
    )


def _url(sid, token=None):
    base = f"/v1/teleconsult/{sid}/signal"
    return f"{base}?token={token}" if token else base


@pytest.fixture()
def env():
    Base.metadata.drop_all(bind=sync_engine)
    Base.metadata.create_all(bind=sync_engine)
    app.dependency_overrides[get_db] = _override_get_db

    s = SyncSession()
    clinic_a = Clinic(id=uuid4(), name="Tele Clinic A")
    clinic_b = Clinic(id=uuid4(), name="Tele Clinic B")
    doctor_a = ClinicStaff(id=uuid4(), clinic_id=clinic_a.id, phone="td-a", name="Dr A", role="Doctor", is_active=True)
    doctor_b = ClinicStaff(id=uuid4(), clinic_id=clinic_b.id, phone="td-b", name="Dr B", role="Doctor", is_active=True)
    patient_a = Patient(id=uuid4(), clinic_id=clinic_a.id, phone="tp-a", name="Pat A")
    patient_a2 = Patient(id=uuid4(), clinic_id=clinic_a.id, phone="tp-a2", name="Pat A2")
    patient_b = Patient(id=uuid4(), clinic_id=clinic_b.id, phone="tp-b", name="Pat B")
    session = TeleconsultSession(
        id=uuid4(), clinic_id=clinic_a.id, patient_id=patient_a.id,
        doctor_id=doctor_a.id, status="active",
    )
    s.add_all([clinic_a, clinic_b, doctor_a, doctor_b, patient_a, patient_a2, patient_b, session])
    s.commit()
    ctx = {
        "sid": str(session.id),
        "patient_token": _token(patient_a.id, "patient", clinic_a.id),
        "doctor_token": _token(doctor_a.id, "staff", clinic_a.id),
        "other_patient_token": _token(patient_a2.id, "patient", clinic_a.id),
        "cross_patient_token": _token(patient_b.id, "patient", clinic_b.id),
        "cross_staff_token": _token(doctor_b.id, "staff", clinic_b.id),
    }
    s.close()
    yield ctx

    app.dependency_overrides.pop(get_db, None)
    Base.metadata.drop_all(bind=sync_engine)
    sync_engine.dispose()
    async_engine.sync_engine.dispose()
    if Path(TEST_DB_PATH).exists():
        try:
            Path(TEST_DB_PATH).unlink()
        except OSError:
            pass


# ── Authorized parties can join ───────────────────────────────────────────────

def test_signal_patient_can_connect(env):
    with client.websocket_connect(_url(env["sid"], env["patient_token"])) as ws:
        ws.close()


def test_signal_doctor_can_connect(env):
    with client.websocket_connect(_url(env["sid"], env["doctor_token"])) as ws:
        ws.close()


# ── Everyone else is closed before accept() ───────────────────────────────────

def test_signal_rejects_missing_token(env):
    with pytest.raises(Exception):
        with client.websocket_connect(_url(env["sid"])) as ws:
            ws.receive_text()


def test_signal_rejects_other_patient_same_clinic(env):
    with pytest.raises(Exception):
        with client.websocket_connect(_url(env["sid"], env["other_patient_token"])) as ws:
            ws.receive_text()


def test_signal_rejects_cross_clinic_patient(env):
    with pytest.raises(Exception):
        with client.websocket_connect(_url(env["sid"], env["cross_patient_token"])) as ws:
            ws.receive_text()


def test_signal_rejects_cross_clinic_staff(env):
    with pytest.raises(Exception):
        with client.websocket_connect(_url(env["sid"], env["cross_staff_token"])) as ws:
            ws.receive_text()


# ── Relay still works; `from` is authenticated, not client-controlled ─────────

def test_signal_relay_stamps_authenticated_from(env):
    sid = env["sid"]
    with client.websocket_connect(_url(sid, env["doctor_token"])) as ws_doc, \
         client.websocket_connect(_url(sid, env["patient_token"])) as ws_pat:
        # Patient sends an offer with a spoofed `from`.
        ws_pat.send_json({"type": "offer", "sdp": "fake-sdp", "from": "attacker"})
        msg = ws_doc.receive_json()
        while msg.get("type") == "peer-joined":  # skip join notifications
            msg = ws_doc.receive_json()
        assert msg["type"] == "offer"
        assert msg["sdp"] == "fake-sdp"
        assert msg["from"] == "patient"  # authenticated role, not "attacker"
