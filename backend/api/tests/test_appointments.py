"""Appointment double-booking prevention.

Covers the app-level 409 slot-conflict check and that cancelled/rejected slots
remain re-bookable, plus clinic isolation of the conflict rule. The partial
unique index is the DB backstop for concurrent inserts; here we assert the
observable contract through the API. Migration up/down is exercised separately
in test_appointment_migration.
"""
import os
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

from src.main import app
from src.database import Base, get_db
from src.models import Clinic, ClinicStaff, Patient
from src.security import create_access_token

TEST_DB_PATH = "./test_appointments.db"
TEST_DATABASE_URL = f"sqlite:///{TEST_DB_PATH}"

engine = create_engine(TEST_DATABASE_URL, connect_args={"check_same_thread": False})
TestingSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

async_engine = create_async_engine(
    TEST_DATABASE_URL.replace("sqlite:///", "sqlite+aiosqlite:///"), poolclass=NullPool
)
AsyncTestingSessionLocal = async_sessionmaker(bind=async_engine, expire_on_commit=False)


async def override_get_db():
    async with AsyncTestingSessionLocal() as db:
        yield db


@pytest.fixture(autouse=True)
def setup_teardown():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    app.dependency_overrides[get_db] = override_get_db
    yield
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()
    async_engine.sync_engine.dispose()
    if os.path.exists(TEST_DB_PATH):
        try:
            os.remove(TEST_DB_PATH)
        except OSError:
            pass


def _seed_clinic(name: str):
    """Create a clinic with one doctor and one patient; return their ids + a
    patient JWT that books for that patient."""
    db = TestingSessionLocal()
    clinic = Clinic(id=uuid4(), name=name)
    doctor = ClinicStaff(
        id=uuid4(), clinic_id=clinic.id, phone=f"+1555{uuid4().int % 10000000:07d}",
        name="Dr. Slot", role="Doctor", is_active=True,
    )
    patient = Patient(
        id=uuid4(), clinic_id=clinic.id, name="Slot Patient",
        phone=f"+1666{uuid4().int % 10000000:07d}",
    )
    db.add_all([clinic, doctor, patient])
    db.commit()
    ids = {"clinic_id": clinic.id, "doctor_id": doctor.id, "patient_id": patient.id}
    db.close()
    token = create_access_token(
        data={"sub": str(ids["patient_id"]), "sub_type": "patient", "clinic_id": str(ids["clinic_id"])},
        expires_delta=timedelta(minutes=15),
    )
    return ids, {"Authorization": f"Bearer {token}"}


def _payload(ids, *, time="10:00", date="2026-08-01", status="pending"):
    return {
        "clinic_id": str(ids["clinic_id"]),
        "patient_id": str(ids["patient_id"]),
        "doctor_id": str(ids["doctor_id"]),
        "appointment_date": date,
        "appointment_time": time,
        "status": status,
    }


def test_double_book_same_slot_returns_409():
    ids, headers = _seed_clinic("Slot Clinic A")
    with TestClient(app) as client:
        first = client.post("/v1/appointments/", json=_payload(ids), headers=headers)
        assert first.status_code == 201

        second = client.post("/v1/appointments/", json=_payload(ids), headers=headers)
        assert second.status_code == 409
        assert "already has an appointment" in second.json()["detail"]


def test_different_time_and_different_doctor_both_succeed():
    ids, headers = _seed_clinic("Slot Clinic B")
    # A second doctor in the same clinic.
    db = TestingSessionLocal()
    other_doctor = ClinicStaff(
        id=uuid4(), clinic_id=ids["clinic_id"], phone=f"+1777{uuid4().int % 10000000:07d}",
        name="Dr. Other", role="Doctor", is_active=True,
    )
    db.add(other_doctor)
    db.commit()
    other_doctor_id = other_doctor.id
    db.close()

    with TestClient(app) as client:
        assert client.post("/v1/appointments/", json=_payload(ids, time="10:00"), headers=headers).status_code == 201
        # Same doctor, different time -> ok.
        assert client.post("/v1/appointments/", json=_payload(ids, time="11:00"), headers=headers).status_code == 201
        # Different doctor, same time -> ok.
        other = _payload(ids, time="10:00")
        other["doctor_id"] = str(other_doctor_id)
        assert client.post("/v1/appointments/", json=other, headers=headers).status_code == 201


def test_slot_is_rebookable_after_cancel():
    ids, headers = _seed_clinic("Slot Clinic C")
    with TestClient(app) as client:
        first = client.post("/v1/appointments/", json=_payload(ids), headers=headers)
        assert first.status_code == 201
        appt_id = first.json()["id"]

        # Cancelling frees the slot.
        cancel = client.patch(f"/v1/appointments/{appt_id}/cancel", headers=headers)
        assert cancel.status_code == 200
        assert cancel.json()["status"] == "cancelled"

        # Re-booking the same slot now succeeds.
        rebook = client.post("/v1/appointments/", json=_payload(ids), headers=headers)
        assert rebook.status_code == 201


def test_same_slot_in_another_clinic_does_not_conflict():
    ids_a, headers_a = _seed_clinic("Slot Clinic D1")
    ids_b, headers_b = _seed_clinic("Slot Clinic D2")
    with TestClient(app) as client:
        assert client.post("/v1/appointments/", json=_payload(ids_a), headers=headers_a).status_code == 201
        # Identical date/time in a different clinic (different doctor) must not conflict.
        assert client.post("/v1/appointments/", json=_payload(ids_b), headers=headers_b).status_code == 201
