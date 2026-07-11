import os
import random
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

TEST_DB_PATH = "./test_e2e_doctor_flow.db"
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


def test_full_doctor_lifecycle():
    random_phone = f"9{random.randint(100000000, 999999999)}"

    register_payload = {
        "name": "Dr. Industrial Lifecycle",
        "phone": random_phone,
        "qualifications": "MBBS, MD (Internal Medicine), Fellowship in Diabetology",
        "specialization": "Internal Medicine & Diabetology",
        "registration_number": "WBMC-REG-2026-0001",
        "clinic_name": "PulseDesk Advanced Care Center",
        "clinic_address": "221B Industrial Avenue, Kolkata, WB 700001",
        "clinic_phone": "+91-33-4000-2200",
    }

    expected_staff_keys = {
        "id",
        "clinic_id",
        "phone",
        "name",
        "role",
        "is_active",
        "created_at",
        "permissions",
        "can_add_patient",
        "can_manage_appointments",
        "can_manage_billing",
        "can_record_vitals",
        "can_manage_lab_tests",
        "can_manage_branch_admin",
        "can_manage_pharmacy",
            "access_token",
            "refresh_token",
    }

    with TestClient(app) as client:
        register_response = client.post("/v1/auth/doctor/register", json=register_payload)
        assert register_response.status_code == 200

        register_body = register_response.json()
        assert set(register_body.keys()) == expected_staff_keys
        assert register_body["phone"] == random_phone
        assert register_body["name"] == register_payload["name"]
        assert register_body["role"] == "Doctor"
        assert isinstance(register_body["permissions"], dict)

        request_otp_response = client.post(
            "/v1/auth/request-otp",
            json={"phone": random_phone},
        )
        assert request_otp_response.status_code == 200
        # Anti-enumeration: login request-otp returns a generic message identical
        # for registered and unregistered numbers.
        assert (
            request_otp_response.json()["message"]
            == "If this number is registered, an OTP has been sent."
        )
        dynamic_otp = "123456"

        verify_response = client.post(
            "/v1/auth/verify-otp",
            json={"phone": random_phone, "otp": dynamic_otp},
        )
        assert verify_response.status_code == 200

        verify_body = verify_response.json()
        assert set(verify_body.keys()) == expected_staff_keys
        assert verify_body["id"] == register_body["id"]
        assert verify_body["phone"] == random_phone
        assert verify_body["permissions"]["qualifications"] == register_payload["qualifications"]
        assert verify_body["permissions"]["specialization"] == register_payload["specialization"]
        assert verify_body["permissions"]["registration_number"] == register_payload["registration_number"]
        assert verify_body["permissions"]["clinic_phone"] == register_payload["clinic_phone"]
