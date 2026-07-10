"""Pagination + bounds on list endpoints.

Covers the endpoints that were unbounded (vitals, records, visits, patient
prescriptions) plus the hard cap now enforced on every existing skip/limit
endpoint. Focuses on behavior/contracts, not incidental response shape.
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
from src.models import Clinic, ClinicStaff, Patient, VitalSign, MedicalRecord, Visit
from src.security import create_access_token

TEST_DB_PATH = "./test_pagination.db"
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
    clinic = Clinic(id=uuid4(), name="Pagination Clinic")
    staff = ClinicStaff(
        id=uuid4(), clinic_id=clinic.id, phone="+15559990000",
        name="Dr. Page", role="Doctor", is_active=True,
    )
    patient = Patient(
        id=uuid4(), clinic_id=clinic.id, phone="+15559990001", name="Paginated Patient",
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


# ── vitals: was fully unbounded ───────────────────────────────────────────

def test_vitals_default_cap_and_stable_order(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    staff = clinic_patient_staff["staff"]
    patient = clinic_patient_staff["patient"]

    base = datetime.now(timezone.utc)
    for i in range(60):
        db_session.add(VitalSign(
            id=uuid4(), clinic_id=clinic.id, patient_id=patient.id, recorded_by=staff.id,
            systolic_bp=110 + i, recorded_at=base - timedelta(minutes=i),
        ))
    db_session.commit()

    token = _staff_token(clinic.id, staff.id)
    headers = {"Authorization": f"Bearer {token}"}

    # No limit given -> the endpoint's own default cap applies (50), not all 60.
    resp = client.get(f"/v1/vitals/?patient_id={patient.id}", headers=headers)
    assert resp.status_code == 200
    assert len(resp.json()) == 50

    # limit is honored...
    resp = client.get(f"/v1/vitals/?patient_id={patient.id}&limit=10", headers=headers)
    assert resp.status_code == 200
    assert len(resp.json()) == 10

    # ...and clamped at the hard cap: over-limit is rejected (422), not silently truncated.
    resp = client.get(f"/v1/vitals/?patient_id={patient.id}&limit=101", headers=headers)
    assert resp.status_code == 422

    # Ordering is stable across repeated requests with the same params.
    first = client.get(f"/v1/vitals/?patient_id={patient.id}&limit=20", headers=headers).json()
    second = client.get(f"/v1/vitals/?patient_id={patient.id}&limit=20", headers=headers).json()
    assert [v["id"] for v in first] == [v["id"] for v in second]

    # skip pages through the remainder without overlap.
    page1 = client.get(f"/v1/vitals/?patient_id={patient.id}&skip=0&limit=30", headers=headers).json()
    page2 = client.get(f"/v1/vitals/?patient_id={patient.id}&skip=30&limit=30", headers=headers).json()
    assert len(page1) == 30 and len(page2) == 30
    assert {v["id"] for v in page1}.isdisjoint({v["id"] for v in page2})


def test_vitals_isolation_intact_with_pagination(db_session, clinic_patient_staff):
    """Patient A must never see Patient B's paginated vitals."""
    clinic = clinic_patient_staff["clinic"]
    staff = clinic_patient_staff["staff"]
    patient_a = clinic_patient_staff["patient"]
    patient_b = Patient(id=uuid4(), clinic_id=clinic.id, phone="+15559990002", name="Patient B")
    db_session.add(patient_b)
    db_session.add(VitalSign(
        id=uuid4(), clinic_id=clinic.id, patient_id=patient_b.id, recorded_by=staff.id,
        systolic_bp=200, recorded_at=datetime.now(timezone.utc),
    ))
    db_session.commit()

    token_a = _patient_token(clinic.id, patient_a.id)
    headers = {"Authorization": f"Bearer {token_a}"}
    resp = client.get(f"/v1/vitals/?patient_id={patient_b.id}&limit=100", headers=headers)
    assert resp.status_code == 403


# ── medical records: was fully unbounded ──────────────────────────────────

def test_records_default_cap_and_limit_clamped(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    patient = clinic_patient_staff["patient"]

    base = datetime.now(timezone.utc)
    for i in range(55):
        db_session.add(MedicalRecord(
            id=uuid4(), clinic_id=clinic.id, patient_id=patient.id,
            record_type="lab", title=f"Report {i}", file_url=f"reports/{i}.pdf",
            upload_date=base - timedelta(days=i),
        ))
    db_session.commit()

    token = _patient_token(clinic.id, patient.id)
    headers = {"Authorization": f"Bearer {token}"}

    resp = client.get(f"/v1/records/?patient_id={patient.id}", headers=headers)
    assert resp.status_code == 200
    assert len(resp.json()) == 50  # default cap, not all 55

    resp = client.get(f"/v1/records/?patient_id={patient.id}&limit=200", headers=headers)
    assert resp.status_code == 422  # hard cap: 200 exceeds le=100


# ── visits: was fully unbounded ────────────────────────────────────────────

def test_visits_default_cap(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    staff = clinic_patient_staff["staff"]
    patient = clinic_patient_staff["patient"]

    for i in range(55):
        db_session.add(Visit(
            id=uuid4(), clinic_id=clinic.id, patient_id=patient.id, doctor_id=staff.id,
            visit_date=date.today() - timedelta(days=i), chief_complaint=f"Visit {i}",
        ))
    db_session.commit()

    token = _staff_token(clinic.id, staff.id)
    headers = {"Authorization": f"Bearer {token}"}
    resp = client.get(f"/v1/patients/{patient.id}/visits", headers=headers)
    assert resp.status_code == 200
    assert len(resp.json()) == 50


# ── existing skip/limit endpoints: new hard cap ───────────────────────────

@pytest.mark.parametrize(
    "path_template,over_limit",
    [
        ("/v1/appointments/?limit={n}", 101),
        ("/v1/staff/?limit={n}", 201),
        ("/v1/reports/?limit={n}", 101),
        ("/v1/reminders/?limit={n}", 101),
    ],
)
def test_existing_paginated_endpoints_enforce_hard_cap(
    db_session, clinic_patient_staff, path_template, over_limit
):
    clinic = clinic_patient_staff["clinic"]
    staff = clinic_patient_staff["staff"]
    token = _staff_token(clinic.id, staff.id)
    headers = {"Authorization": f"Bearer {token}"}

    resp = client.get(path_template.format(n=over_limit), headers=headers)
    assert resp.status_code == 422


def test_patients_list_default_cap_and_stable_alpha_order(db_session, clinic_patient_staff):
    clinic = clinic_patient_staff["clinic"]
    staff = clinic_patient_staff["staff"]

    names = ["Zed", "Amy", "Mona", "Bo"]
    for n in names:
        db_session.add(Patient(id=uuid4(), clinic_id=clinic.id, phone=f"+1555{hash(n) % 10000:04d}", name=n))
    db_session.commit()

    token = _staff_token(clinic.id, staff.id)
    headers = {"Authorization": f"Bearer {token}"}
    resp = client.get("/v1/patients/?limit=100", headers=headers)
    assert resp.status_code == 200
    body = resp.json()
    # the fixture patient ("Paginated Patient") plus the four above, alphabetically ordered
    returned_names = [p["name"] for p in body]
    assert returned_names == sorted(returned_names)

    # over-limit is rejected, not silently truncated
    resp = client.get("/v1/patients/?limit=101", headers=headers)
    assert resp.status_code == 422
