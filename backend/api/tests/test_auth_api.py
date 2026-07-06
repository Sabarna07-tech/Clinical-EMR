import os
import sys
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

TEST_DB_PATH = "./test_auth_api.db"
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


def test_doctor_register_and_login_flow_returns_expected_json_structure():
    with TestClient(app) as client:
        register_payload = {
            "phone": "7777777777",
            "name": "Dr. Register Flow",
            "specialization": "General Medicine",
            "clinic_name": "Flow Clinic",
            "clinic_address": "Kolkata",
        }

        register_response = client.post("/v1/auth/doctor/register", json=register_payload)
        assert register_response.status_code == 200

        register_body = register_response.json()
        expected_keys = {
            "id",
            "clinic_id",
            "name",
            "role",
            "phone",
            "is_active",
            "created_at",
            "permissions",
            "can_add_patient",
            "can_manage_appointments",
            "can_manage_billing",
            "can_record_vitals",
            "can_manage_lab_tests",
            "can_manage_branch_admin",
            "access_token",
            "refresh_token",
        }
        assert set(register_body.keys()) == expected_keys
        assert register_body["name"] == "Dr. Register Flow"
        assert register_body["role"] == "Doctor"
        assert register_body["phone"] == "7777777777"
        assert register_body["can_add_patient"] is True
        assert register_body["can_manage_appointments"] is True
        assert register_body["can_manage_billing"] is True
        assert register_body["can_record_vitals"] is True
        assert register_body["can_manage_lab_tests"] is True
        assert register_body["can_manage_branch_admin"] is True

        request_otp_response = client.post("/v1/auth/request-otp", json={"phone": "7777777777"})
        assert request_otp_response.status_code == 200
        # Anti-enumeration: login request-otp now returns a generic message that
        # is identical for registered and unregistered numbers.
        assert (
            request_otp_response.json()["message"]
            == "If this number is registered, an OTP has been sent."
        )
        dynamic_otp = "123456"

        login_response = client.post(
            "/v1/auth/verify-otp",
            json={"phone": "7777777777", "otp": dynamic_otp},
        )
        assert login_response.status_code == 200

        login_body = login_response.json()
        assert set(login_body.keys()) == expected_keys
        assert login_body["id"] == register_body["id"]
        assert login_body["phone"] == register_body["phone"]
        assert login_body["role"] == "Doctor"


def test_doctor_register_rejects_duplicate_phone():
    with TestClient(app) as client:
        payload = {
            "phone": "8888888888",
            "name": "Dr. Duplicate",
            "specialization": "Cardiology",
            "clinic_name": "Duplicate Clinic",
            "clinic_address": "New Town",
        }

        first_response = client.post("/v1/auth/doctor/register", json=payload)
        assert first_response.status_code == 200

        second_response = client.post("/v1/auth/doctor/register", json=payload)
        assert second_response.status_code == 400
        assert second_response.json() == {
            "detail": "A doctor account with this phone number already exists."
        }


def test_patient_registration_and_login_flow():
    with TestClient(app) as client:
        phone = "9666666666"

        # 1. Request OTP for unknown patient should return registration_required=True
        request_otp_response = client.post(
            "/v1/auth/patient/request-otp",
            json={"phone": phone},
        )
        assert request_otp_response.status_code == 200
        assert request_otp_response.json()["registration_required"] is True

        # 2. Register the patient
        # We need a clinic ID. Let's create one.
        from src.models import Clinic
        db = TestingSessionLocal()
        test_clinic = Clinic(name="Test Clinic")
        db.add(test_clinic)
        db.commit()
        db.refresh(test_clinic)
        clinic_id_str = str(test_clinic.id)
        db.close()

        register_response = client.post(
            "/v1/auth/patient/register",
            json={
                "phone": phone,
                "name": "John Doe",
                "clinic_id": clinic_id_str,
                "gender": "Male"
            }
        )
        assert register_response.status_code == 200
        register_body = register_response.json()
        assert register_body["message"] == "Registration successful. OTP sent for verification."
        
        # 3. Verify OTP
        dynamic_pat_otp = "123456"
        verify_response = client.post(
            "/v1/auth/patient/verify-otp",
            json={"phone": phone, "otp": dynamic_pat_otp, "clinic_id": clinic_id_str},
        )
        assert verify_response.status_code == 200

        verify_body = verify_response.json()
        assert verify_body["phone"] == phone
        assert verify_body["clinic_id"] == clinic_id_str
        assert "access_token" in verify_body
        assert "refresh_token" in verify_body
        assert "id" in verify_body
