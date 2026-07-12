"""End-to-end tests for the ABDM router: feature-flag gating, ABHA OTP
enrolment persisting to the patient record, and consent-gated HIP sharing.

Uses ``MockAbdmClient`` injected via FastAPI dependency override, so no
network call ever reaches the real NHA gateway (matches the pattern in
test_pharmacy_api.py / test_queue_api.py).
"""
import os
import sys
from datetime import timedelta
from pathlib import Path

from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.abdm import MockAbdmClient, get_abdm_client
from src.database import Base, get_db
from src.main import app
from src.security import create_access_token
from src import hospital_models  # noqa: F401  (register branches table)
from src import lab_models  # noqa: F401  (abdm.py HIP handler queries LabOrder)
from src.models import AuditLog, Clinic, ClinicStaff, ConsentLog, Patient

TEST_DB_PATH = "./test_abdm_api.db"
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


ctx: dict = {}
client = TestClient(app)


def _seed():
    db = TestingSessionLocal()
    try:
        clinic = Clinic(name="ABDM Clinic", address="Kolkata", state="West Bengal")
        db.add(clinic)
        db.flush()

        doctor = ClinicStaff(clinic_id=clinic.id, role="Doctor", phone="doc-ph", name="Dr. Roy")
        db.add(doctor)
        db.flush()

        patient = Patient(clinic_id=clinic.id, phone="+15550001111", name="Asha Patient")
        db.add(patient)
        db.flush()

        ctx.clear()
        ctx.update(clinic_id=clinic.id, doctor_id=doctor.id, patient_id=patient.id)
        db.commit()
    finally:
        db.close()


def setup_function():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    app.dependency_overrides[get_db] = override_get_db
    app.dependency_overrides[get_abdm_client] = lambda: MockAbdmClient()
    os.environ.pop("ABDM_ENABLED", None)
    _seed()


def teardown_function():
    app.dependency_overrides.clear()
    os.environ.pop("ABDM_ENABLED", None)
    Base.metadata.drop_all(bind=engine)
    engine.dispose()
    async_engine.sync_engine.dispose()
    if os.path.exists(TEST_DB_PATH):
        os.remove(TEST_DB_PATH)


def _headers():
    return {"Authorization": "Bearer " + create_access_token(
        {"sub": str(ctx["doctor_id"]), "sub_type": "staff", "clinic_id": str(ctx["clinic_id"]), "role": "staff"},
        expires_delta=timedelta(minutes=15),
    )}


def _patient_row():
    db = TestingSessionLocal()
    try:
        return db.get(Patient, ctx["patient_id"])
    finally:
        db.close()


# ═══════════════════════════════════════════════════════════════════════════
# Feature flag
# ═══════════════════════════════════════════════════════════════════════════

def test_abdm_endpoints_are_404_when_flag_disabled():
    r = client.post(
        "/v1/abdm/abha/otp/request",
        json={"patient_id": str(ctx["patient_id"]), "channel": "mobile"},
        headers=_headers(),
    )
    assert r.status_code == 404


# ═══════════════════════════════════════════════════════════════════════════
# ABHA OTP enrolment
# ═══════════════════════════════════════════════════════════════════════════

def test_otp_verify_persists_abha_identifiers(monkeypatch):
    monkeypatch.setenv("ABDM_ENABLED", "true")

    req = client.post(
        "/v1/abdm/abha/otp/request",
        json={"patient_id": str(ctx["patient_id"]), "channel": "mobile"},
        headers=_headers(),
    )
    assert req.status_code == 200, req.text
    txn = req.json()["transaction_id"]

    ok = client.post(
        "/v1/abdm/abha/otp/verify",
        json={"patient_id": str(ctx["patient_id"]), "transaction_id": txn, "otp": "000000"},
        headers=_headers(),
    )
    assert ok.status_code == 200, ok.text
    body = ok.json()
    assert body["abha_id"] and body["abha_address"]

    patient = _patient_row()
    assert patient.abha_id == body["abha_id"]
    assert patient.abha_address == body["abha_address"]


def test_otp_verify_failure_does_not_persist_and_surfaces_cleanly(monkeypatch):
    monkeypatch.setenv("ABDM_ENABLED", "true")

    req = client.post(
        "/v1/abdm/abha/otp/request",
        json={"patient_id": str(ctx["patient_id"]), "channel": "mobile"},
        headers=_headers(),
    )
    txn = req.json()["transaction_id"]

    bad = client.post(
        "/v1/abdm/abha/otp/verify",
        json={"patient_id": str(ctx["patient_id"]), "transaction_id": txn, "otp": "111111"},
        headers=_headers(),
    )
    assert bad.status_code == 400

    patient = _patient_row()
    assert patient.abha_id is None
    assert patient.abha_address is None


# ═══════════════════════════════════════════════════════════════════════════
# Consent-gated HIP sharing
# ═══════════════════════════════════════════════════════════════════════════

def _verify_abha(monkeypatch):
    monkeypatch.setenv("ABDM_ENABLED", "true")
    req = client.post(
        "/v1/abdm/abha/otp/request",
        json={"patient_id": str(ctx["patient_id"]), "channel": "mobile"},
        headers=_headers(),
    )
    txn = req.json()["transaction_id"]
    client.post(
        "/v1/abdm/abha/otp/verify",
        json={"patient_id": str(ctx["patient_id"]), "transaction_id": txn, "otp": "000000"},
        headers=_headers(),
    )


def test_hip_records_refused_without_matching_consent(monkeypatch):
    _verify_abha(monkeypatch)
    r = client.post(
        "/v1/abdm/hip/records",
        json={"patient_id": str(ctx["patient_id"]), "consent_artifact_ref": "consent-ref-1"},
        headers=_headers(),
    )
    assert r.status_code == 403


def test_hip_records_served_and_audited_with_granted_consent(monkeypatch):
    _verify_abha(monkeypatch)

    db = TestingSessionLocal()
    try:
        db.add(ConsentLog(
            patient_id=ctx["patient_id"], clinic_id=ctx["clinic_id"],
            consent_type="abdm_data_share", status="granted", artifact_ref="consent-ref-1",
        ))
        db.commit()
    finally:
        db.close()

    r = client.post(
        "/v1/abdm/hip/records",
        json={"patient_id": str(ctx["patient_id"]), "consent_artifact_ref": "consent-ref-1"},
        headers=_headers(),
    )
    assert r.status_code == 200, r.text
    bundle = r.json()
    assert bundle["resourceType"] == "Bundle"
    assert any(e["resource"]["resourceType"] == "Patient" for e in bundle["entry"])

    db = TestingSessionLocal()
    try:
        rows = db.query(AuditLog).filter(AuditLog.action == "share_abdm_records").all()
        assert len(rows) == 1
        assert rows[0].entity_id == str(ctx["patient_id"])
    finally:
        db.close()


def test_hip_records_wrong_consent_artifact_ref_refused(monkeypatch):
    _verify_abha(monkeypatch)

    db = TestingSessionLocal()
    try:
        db.add(ConsentLog(
            patient_id=ctx["patient_id"], clinic_id=ctx["clinic_id"],
            consent_type="abdm_data_share", status="granted", artifact_ref="consent-ref-1",
        ))
        db.commit()
    finally:
        db.close()

    r = client.post(
        "/v1/abdm/hip/records",
        json={"patient_id": str(ctx["patient_id"]), "consent_artifact_ref": "some-other-ref"},
        headers=_headers(),
    )
    assert r.status_code == 403
