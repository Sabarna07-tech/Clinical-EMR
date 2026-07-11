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
from src.models import Clinic, OtpChallenge
from src.security import create_registration_token
from src.sms import SmsSender, get_sms_sender


class _CapturingSender(SmsSender):
    """Test SMS backend that records (phone, otp) instead of sending."""

    def __init__(self) -> None:
        self.calls: list[tuple[str, str]] = []

    async def send_otp(self, phone: str, otp: str) -> None:
        self.calls.append((phone, otp))


PATIENT_OTP_MESSAGE = "If this number can receive OTP, a code has been sent."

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
            "can_manage_pharmacy",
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
    """Reveal-after-verify onboarding: request OTP → verify (learn registration is
    required + get a scoped token) → register → then a normal login works."""
    with TestClient(app) as client:
        phone = "9666666666"

        # 1. Request OTP — generic, non-enumerating response (no registration hint).
        request_otp_response = client.post(
            "/v1/auth/patient/request-otp",
            json={"phone": phone},
        )
        assert request_otp_response.status_code == 200
        assert request_otp_response.json() == {"message": PATIENT_OTP_MESSAGE}

        # 2. Verify OTP for the (as-yet unregistered) phone. Registration status is
        #    disclosed only now, behind proof-of-possession, with a scoped token.
        verify_response = client.post(
            "/v1/auth/patient/verify-otp",
            json={"phone": phone, "otp": "123456"},
        )
        assert verify_response.status_code == 200
        verify_body = verify_response.json()
        assert verify_body["registration_required"] is True
        registration_token = verify_body["registration_token"]
        assert registration_token

        # 3. Complete registration with the scoped token (need a clinic to join).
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
                "gender": "Male",
                "registration_token": registration_token,
            },
        )
        assert register_response.status_code == 200
        register_body = register_response.json()
        assert register_body["phone"] == phone
        assert register_body["clinic_id"] == clinic_id_str
        assert register_body["name"] == "John Doe"
        assert "access_token" in register_body
        assert "refresh_token" in register_body
        assert "id" in register_body

        # 4. A subsequent login for the now-registered patient returns tokens
        #    directly (no registration_required).
        client.post("/v1/auth/patient/request-otp", json={"phone": phone})
        login_response = client.post(
            "/v1/auth/patient/verify-otp",
            json={"phone": phone, "otp": "123456", "clinic_id": clinic_id_str},
        )
        assert login_response.status_code == 200
        login_body = login_response.json()
        assert "registration_required" not in login_body
        assert login_body["id"] == register_body["id"]
        assert login_body["phone"] == phone
        assert "access_token" in login_body


def test_patient_request_otp_is_non_enumerating():
    """patient/request-otp must be indistinguishable for a registered vs an
    unregistered number: same status, same body, both mint a challenge and both
    attempt an SMS send. No pre-verification registration signal leaks."""
    sender = _CapturingSender()
    app.dependency_overrides[get_sms_sender] = lambda: sender

    registered_phone = "9600000001"
    unregistered_phone = "9600000002"

    # Seed a registered patient for the "known" number.
    db = TestingSessionLocal()
    clinic = Clinic(name="Enum Clinic")
    db.add(clinic)
    db.commit()
    db.refresh(clinic)
    from src.models import Patient
    db.add(Patient(clinic_id=clinic.id, phone=registered_phone, name="Known"))
    db.commit()
    db.close()

    with TestClient(app) as client:
        reg_resp = client.post("/v1/auth/patient/request-otp", json={"phone": registered_phone})
        unreg_resp = client.post("/v1/auth/patient/request-otp", json={"phone": unregistered_phone})

    # Identical status + body — no registration_required / clinic_id disclosed.
    assert reg_resp.status_code == unreg_resp.status_code == 200
    assert reg_resp.json() == unreg_resp.json() == {"message": PATIENT_OTP_MESSAGE}

    # Both numbers got a challenge and a send attempt (unknown numbers are OTP'd too).
    assert (registered_phone, "123456") in sender.calls
    assert (unregistered_phone, "123456") in sender.calls

    db = TestingSessionLocal()
    for phone in (registered_phone, unregistered_phone):
        rows = db.query(OtpChallenge).filter(OtpChallenge.phone == phone).all()
        assert len(rows) == 1
    db.close()


def test_registration_token_cannot_hijack_existing_account():
    """A registration token proves phone possession, but must not let the holder
    overwrite/hijack a profile that already exists at the target clinic; and
    registration without a token is rejected outright."""
    with TestClient(app) as client:
        phone = "9611111111"

        db = TestingSessionLocal()
        clinic = Clinic(name="Hijack Clinic")
        db.add(clinic)
        db.commit()
        db.refresh(clinic)
        clinic_id_str = str(clinic.id)
        from src.models import Patient
        db.add(Patient(clinic_id=clinic.id, phone=phone, name="Original Owner"))
        db.commit()
        db.close()

        # Legitimately verify possession of the phone → get a registration token.
        client.post("/v1/auth/patient/request-otp", json={"phone": phone})
        verify_body = client.post(
            "/v1/auth/patient/verify-otp",
            json={"phone": phone, "otp": "123456"},
        ).json()
        # An existing patient logs in — no token to hijack with in the first place.
        assert "registration_required" not in verify_body

        # Even wielding a valid token for this phone, re-registering at the same
        # clinic is refused (can't overwrite the existing account).
        token = create_registration_token(phone)
        hijack = client.post(
            "/v1/auth/patient/register",
            json={
                "phone": phone,
                "name": "Impostor",
                "clinic_id": clinic_id_str,
                "registration_token": token,
            },
        )
        assert hijack.status_code == 400

        # Registration with no token at all is rejected (401), not silently allowed.
        no_token = client.post(
            "/v1/auth/patient/register",
            json={"phone": "9622222222", "name": "No Token", "clinic_id": clinic_id_str},
        )
        assert no_token.status_code == 401
