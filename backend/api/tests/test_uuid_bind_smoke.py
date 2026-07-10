"""Guardrail smoke tests for the systemic JWT-id -> UUID coercion sweep.

Each of these list/get endpoints previously took a raw string straight off
the decoded JWT (``token.get("clinic_id")``/``token.get("sub")``) into a
SQLAlchemy filter against a ``UUID`` column. That crashes SQLite's UUID bind
processor (and is fragile on asyncpg) — see ``security.as_uuid``. None of
these endpoints had any prior test coverage exercising a real 200 response,
so the bug went unnoticed. These tests just assert the endpoints work at
all; they are not meant to re-test business logic already covered elsewhere.
"""
import os
import sys
from datetime import date, datetime, timedelta, timezone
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
from src.models import (
    Clinic,
    ClinicStaff,
    InvoiceRecord,
    Patient,
    PatientAllergy,
    Reminder,
    ReportRecord,
)
from src.security import create_access_token

TEST_DB_PATH = "./test_uuid_bind_smoke.db"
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


@pytest.fixture(scope="function")
def db_session():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    app.dependency_overrides[get_db] = override_get_db
    db = TestingSessionLocal()
    yield db
    db.close()
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()
    async_engine.sync_engine.dispose()
    if os.path.exists(TEST_DB_PATH):
        try:
            os.remove(TEST_DB_PATH)
        except OSError:
            pass


@pytest.fixture(scope="function")
def clinic_patient_staff(db_session):
    clinic = Clinic(id=uuid4(), name="Smoke Clinic")
    staff = ClinicStaff(
        id=uuid4(), clinic_id=clinic.id, phone="+15558880000",
        name="Dr. Smoke", role="Doctor", is_active=True,
    )
    patient = Patient(
        id=uuid4(), clinic_id=clinic.id, phone="+15558880001", name="Smoke Patient",
    )
    db_session.add_all([clinic, staff, patient])
    db_session.commit()
    db_session.refresh(clinic)
    db_session.refresh(staff)
    db_session.refresh(patient)
    return {"clinic": clinic, "staff": staff, "patient": patient}


def _staff_token(clinic_id, staff_id):
    return create_access_token(
        data={"sub": str(staff_id), "sub_type": "staff", "clinic_id": str(clinic_id)},
        expires_delta=timedelta(minutes=15),
    )


def _patient_token(clinic_id, patient_id):
    return create_access_token(
        data={"sub": str(patient_id), "sub_type": "patient", "clinic_id": str(clinic_id)},
        expires_delta=timedelta(minutes=15),
    )


client = TestClient(app)


# ── billing: list_invoices / get_invoice ───────────────────────────────────


def test_list_invoices_staff_token(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]
    staff = clinic_patient_staff["staff"]
    db_session.add(InvoiceRecord(
        id=uuid4(), clinic_id=clinic.id, patient_id=patient.id, total_amount=100.0,
    ))
    db_session.commit()

    token = _staff_token(clinic.id, staff.id)
    resp = client.get("/v1/invoices/", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    assert len(resp.json()) == 1


def test_list_invoices_patient_token_and_filter(db_session, clinic_patient_staff):
    """Exercises both the clinic_id and the patient_id coercion paths."""
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]
    invoice_id = uuid4()
    db_session.add(InvoiceRecord(
        id=invoice_id, clinic_id=clinic.id, patient_id=patient.id, total_amount=50.0,
    ))
    db_session.commit()

    token = _patient_token(clinic.id, patient.id)
    resp = client.get(
        f"/v1/invoices/?patient_id={patient.id}", headers={"Authorization": f"Bearer {token}"}
    )
    assert resp.status_code == 200
    assert [inv["id"] for inv in resp.json()] == [str(invoice_id)]


def test_get_invoice_staff_token(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]
    staff = clinic_patient_staff["staff"]
    invoice_id = uuid4()
    db_session.add(InvoiceRecord(
        id=invoice_id, clinic_id=clinic.id, patient_id=patient.id, total_amount=75.0,
    ))
    db_session.commit()

    token = _staff_token(clinic.id, staff.id)
    resp = client.get(f"/v1/invoices/{invoice_id}", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    assert resp.json()["id"] == str(invoice_id)


# ── clinical_safety: get_patient_allergies ─────────────────────────────────


def test_get_patient_allergies_staff_token(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]
    staff = clinic_patient_staff["staff"]
    db_session.add(PatientAllergy(
        id=uuid4(), patient_id=patient.id, clinic_id=clinic.id,
        allergen="Penicillin", severity="severe",
    ))
    db_session.commit()

    token = _staff_token(clinic.id, staff.id)
    resp = client.get(
        f"/v1/safety/patient/{patient.id}/allergies", headers={"Authorization": f"Bearer {token}"}
    )
    assert resp.status_code == 200
    assert len(resp.json()) == 1


# ── patients: get_me ────────────────────────────────────────────────────────


def test_get_me_patient_token(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]

    token = _patient_token(clinic.id, patient.id)
    resp = client.get("/v1/patients/me", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    assert resp.json()["id"] == str(patient.id)


# ── reminders: list_reminders ──────────────────────────────────────────────


def test_list_reminders_staff_token(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]
    staff = clinic_patient_staff["staff"]
    db_session.add(Reminder(
        id=uuid4(), clinic_id=clinic.id, patient_id=patient.id, created_by=staff.id,
        reminder_type="follow_up", title="Follow up", due_date=date.today(),
    ))
    db_session.commit()

    token = _staff_token(clinic.id, staff.id)
    resp = client.get("/v1/reminders/", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    assert len(resp.json()) == 1


def test_list_reminders_patient_token(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]
    staff = clinic_patient_staff["staff"]
    db_session.add(Reminder(
        id=uuid4(), clinic_id=clinic.id, patient_id=patient.id, created_by=staff.id,
        reminder_type="medication", title="Take meds", due_date=date.today(),
    ))
    db_session.commit()

    token = _patient_token(clinic.id, patient.id)
    resp = client.get("/v1/reminders/", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    assert len(resp.json()) == 1


# ── reports: list_reports / get_report ─────────────────────────────────────


def test_list_reports_staff_token_with_patient_filter(db_session, clinic_patient_staff):
    """Exercises both the clinic_id and the patient_id coercion paths."""
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]
    staff = clinic_patient_staff["staff"]
    db_session.add(ReportRecord(
        id=uuid4(), clinic_id=clinic.id, patient_id=patient.id,
        report_type="lab", title="CBC", uploaded_by=staff.id,
    ))
    db_session.commit()

    token = _staff_token(clinic.id, staff.id)
    resp = client.get(
        f"/v1/reports/?patient_id={patient.id}", headers={"Authorization": f"Bearer {token}"}
    )
    assert resp.status_code == 200
    assert len(resp.json()) == 1


def test_list_reports_patient_token(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]
    staff = clinic_patient_staff["staff"]
    db_session.add(ReportRecord(
        id=uuid4(), clinic_id=clinic.id, patient_id=patient.id,
        report_type="lab", title="CBC", uploaded_by=staff.id,
    ))
    db_session.commit()

    token = _patient_token(clinic.id, patient.id)
    resp = client.get("/v1/reports/", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    assert len(resp.json()) == 1


def test_get_report_staff_token(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]
    staff = clinic_patient_staff["staff"]
    report_id = uuid4()
    db_session.add(ReportRecord(
        id=report_id, clinic_id=clinic.id, patient_id=patient.id,
        report_type="lab", title="CBC", uploaded_by=staff.id,
    ))
    db_session.commit()

    token = _staff_token(clinic.id, staff.id)
    resp = client.get(f"/v1/reports/{report_id}", headers={"Authorization": f"Bearer {token}"})
    assert resp.status_code == 200
    assert resp.json()["id"] == str(report_id)
