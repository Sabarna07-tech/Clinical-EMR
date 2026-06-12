import os
import sys
from datetime import date, datetime
from pathlib import Path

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
from src.models import Clinic, ClinicStaff, Patient, Visit, VitalSign
from src.routers import ai as ai_router

TEST_DB_PATH = "./test_ai_router.db"
TEST_DATABASE_URL = f"sqlite:///{TEST_DB_PATH}"

engine = create_engine(
    TEST_DATABASE_URL,
    connect_args={"check_same_thread": False},
)
TestingSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)


async_engine = create_async_engine(TEST_DATABASE_URL.replace("sqlite:///", "sqlite+aiosqlite:///"), poolclass=NullPool)
AsyncTestingSessionLocal = async_sessionmaker(bind=async_engine, expire_on_commit=False)


async def override_get_db():
    async with AsyncTestingSessionLocal() as db:
        yield db


def setup_function():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    app.dependency_overrides[get_db] = override_get_db


def teardown_function():
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()
    async_engine.sync_engine.dispose()
    if os.path.exists(TEST_DB_PATH):
        os.remove(TEST_DB_PATH)


def test_generate_summary_returns_json_with_mocked_gemini(monkeypatch):
    class _FakeResponse:
        text = (
            '{"clinical_summary":"Stable patient with mild follow-up needs",'
            '"abnormal_flags":["Elevated fasting glucose"],'
            '"recommended_next_steps":["Repeat fasting glucose in 2 weeks"]}'
        )

    class _FakeModels:
        def generate_content(self, model, contents, config):
            assert model == "gemini-2.5"
            assert "patient" in contents.lower()
            return _FakeResponse()

    class _FakeClient:
        def __init__(self, api_key):
            assert api_key == "test-key"
            self.models = _FakeModels()

    monkeypatch.setenv("GEMINI_API_KEY", "test-key")
    monkeypatch.setattr(ai_router.genai, "Client", _FakeClient)

    db = TestingSessionLocal()
    try:
        clinic = Clinic(name="AI Clinic", address="Kolkata")
        db.add(clinic)
        db.flush()

        doctor = ClinicStaff(
            clinic_id=clinic.id,
            phone="7000000001",
            name="Dr. AI",
            role="Doctor",
            permissions={"can_add_patient": True},
            is_active=True,
        )
        db.add(doctor)
        db.flush()

        patient = Patient(
            clinic_id=clinic.id,
            phone="7000000002",
            name="Patient AI",
            blood_group="B+",
        )
        db.add(patient)
        db.flush()

        visit = Visit(
            clinic_id=clinic.id,
            patient_id=patient.id,
            doctor_id=doctor.id,
            visit_date=date.today(),
            chief_complaint="Fatigue",
            diagnosis="Possible dysglycemia",
            notes="Review glucose trends.",
        )
        db.add(visit)

        vital = VitalSign(
            clinic_id=clinic.id,
            patient_id=patient.id,
            recorded_by=doctor.id,
            systolic_bp=122,
            diastolic_bp=84,
            blood_glucose=138,
            body_weight=71,
            recorded_at=datetime.utcnow(),
        )
        db.add(vital)
        db.commit()

        patient_id = str(patient.id)
        clinic_id = str(clinic.id)
        doctor_id = str(doctor.id)
    finally:
        db.close()

    with TestClient(app) as client:
        from src.security import create_access_token
        access_token = create_access_token({"sub": doctor_id, "sub_type": "staff", "clinic_id": clinic_id})
        
        response = client.post(
            "/v1/ai/generate-summary",
            json={"patient_id": patient_id, "clinic_id": clinic_id},
            headers={"Authorization": f"Bearer {access_token}"}
        )

        assert response.status_code == 200
        
    body = response.json()
    assert set(body.keys()) == {
        "clinical_summary",
        "abnormal_flags",
        "recommended_next_steps",
    }
    assert isinstance(body["clinical_summary"], str)
    assert isinstance(body["abnormal_flags"], list)
    assert isinstance(body["recommended_next_steps"], list)
