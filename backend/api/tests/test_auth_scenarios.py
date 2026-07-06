import pytest
import os
import sys
import random
from pathlib import Path
from fastapi.testclient import TestClient
from datetime import datetime, timedelta, timezone

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.main import app
from src.database import get_db, Base
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool
from src.models import OtpChallenge, RefreshToken, ClinicStaff
from src.security import limiter
from src.sms import SmsSender, get_sms_sender

# Use a separate test DB for these scenarios
TEST_DB_PATH = "./test_auth_scenarios.db"
SQLALCHEMY_DATABASE_URL = f"sqlite:///{TEST_DB_PATH}"
engine = create_engine(SQLALCHEMY_DATABASE_URL, connect_args={"check_same_thread": False})
TestingSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

async_engine = create_async_engine(SQLALCHEMY_DATABASE_URL.replace("sqlite:///", "sqlite+aiosqlite:///"), poolclass=NullPool)
AsyncTestingSessionLocal = async_sessionmaker(bind=async_engine, expire_on_commit=False)


async def override_get_db():
    async with AsyncTestingSessionLocal() as db:
        yield db

@pytest.fixture(autouse=True)
def setup_teardown():
    Base.metadata.create_all(bind=engine)
    os.environ["DEBUG_OTP_MODE"] = "True"
    # Isolate each test from rate-limit state accumulated by other tests (the
    # slowapi limiter is a process-wide singleton) so the 429s these tests assert
    # come from the OTP attempt lockout, not from the per-route request limit.
    limiter.reset()
    app.dependency_overrides[get_db] = override_get_db
    yield
    app.dependency_overrides.clear()
    limiter.reset()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()
    async_engine.sync_engine.dispose()
    try:
        if os.path.exists(TEST_DB_PATH):
            os.remove(TEST_DB_PATH)
    except Exception:
        pass


def test_invalid_otp_limit():
    with TestClient(app) as client:
        phone = f"999{random.randint(1000000, 9999999)}"
        # create doctor first
        reg = client.post("/v1/auth/doctor/register", json={
            "name": "Limit Tester",
            "phone": phone,
            "clinic_name": "Limit Clinic"
        })
        assert reg.status_code == 200
        
        # Request OTP
        req_otp = client.post("/v1/auth/request-otp", json={"phone": phone})
        assert req_otp.status_code == 200
        
        # Try 5 invalid OTPs
        for _ in range(5):
            res = client.post("/v1/auth/verify-otp", json={"phone": phone, "otp": "000000"})
            assert res.status_code == 401
            
        # The 6th attempt should return 429
        res = client.post("/v1/auth/verify-otp", json={"phone": phone, "otp": "000000"})
        assert res.status_code == 429


def test_otp_expiry():
    with TestClient(app) as client:
        phone = f"998{random.randint(1000000, 9999999)}"
        reg = client.post("/v1/auth/doctor/register", json={
            "name": "Expiry Tester",
            "phone": phone,
            "clinic_name": "Expiry Clinic"
        })
        
        req_otp = client.post("/v1/auth/request-otp", json={"phone": phone})
        dev_otp = req_otp.json()["dev_otp"]
        
        # Artificially age the OTP in the DB
        db = TestingSessionLocal()
        challenge = db.query(OtpChallenge).filter(OtpChallenge.phone == phone).first()
        challenge.expires_at = datetime.now(timezone.utc) - timedelta(minutes=1)
        db.commit()
        db.close()
        
        # Verify it fails
        res = client.post("/v1/auth/verify-otp", json={"phone": phone, "otp": dev_otp})
        assert res.status_code == 400
        assert "expired" in res.json()["detail"].lower()


def test_token_refresh_and_logout():
    with TestClient(app) as client:
        phone = f"997{random.randint(1000000, 9999999)}"
        reg = client.post("/v1/auth/doctor/register", json={
            "name": "Refresh Tester",
            "phone": phone,
            "clinic_name": "Refresh Clinic"
        })
        
        req_otp = client.post("/v1/auth/request-otp", json={"phone": phone})
        dev_otp = req_otp.json()["dev_otp"]
        
        login_res = client.post("/v1/auth/verify-otp", json={"phone": phone, "otp": dev_otp})
        assert login_res.status_code == 200
        tokens = login_res.json()
        assert "access_token" in tokens
        assert "refresh_token" in tokens
        
        # Test Refresh
        refresh_res = client.post("/v1/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
        assert refresh_res.status_code == 200
        new_tokens = refresh_res.json()
        assert "access_token" in new_tokens
        assert "refresh_token" in new_tokens
        
        # Test Protected Route with new access token
        # Get staff member logic requires staff token
        protected_res = client.get("/v1/staff/", headers={"Authorization": f"Bearer {new_tokens['access_token']}"})
        assert protected_res.status_code == 200
        
        # Test Logout
        logout_res = client.post("/v1/auth/logout", headers={"Authorization": f"Bearer {new_tokens['access_token']}"})
        assert logout_res.status_code == 200
        
        # Re-using the refresh token should fail now (since logout revokes all refresh tokens)
        refresh_fail_res = client.post("/v1/auth/refresh", json={"refresh_token": new_tokens["refresh_token"]})
        assert refresh_fail_res.status_code == 401


def test_lockout_recovers_via_new_request_otp():
    """After 5 failed verifies lock the challenge (429), a fresh request-otp must
    always mint a new code that verifies — i.e. no permanent lockout."""
    with TestClient(app) as client:
        phone = f"993{random.randint(1000000, 9999999)}"
        reg = client.post("/v1/auth/doctor/register", json={
            "name": "Lockout Recovery",
            "phone": phone,
            "clinic_name": "Recovery Clinic",
        })
        assert reg.status_code == 200

        first = client.post("/v1/auth/request-otp", json={"phone": phone})
        assert first.status_code == 200

        # Exhaust the 5 attempts, then verify is brute-force locked (429).
        for _ in range(5):
            bad = client.post("/v1/auth/verify-otp", json={"phone": phone, "otp": "000000"})
            assert bad.status_code == 401
        locked = client.post("/v1/auth/verify-otp", json={"phone": phone, "otp": "000000"})
        assert locked.status_code == 429

        # Recovery: requesting a new OTP is NOT blocked and clears the lockout...
        second = client.post("/v1/auth/request-otp", json={"phone": phone})
        assert second.status_code == 200
        new_otp = second.json()["dev_otp"]

        # ...and the fresh code verifies successfully.
        ok = client.post("/v1/auth/verify-otp", json={"phone": phone, "otp": new_otp})
        assert ok.status_code == 200
        assert "access_token" in ok.json()


def test_expired_exhausted_challenge_replaced_by_new_request_otp():
    """The original permanent-lockout condition: an unconsumed challenge that is
    BOTH expired and attempt-exhausted. The old code raised 429 on request-otp
    here; the fix must still hand out a fresh, verifiable code."""
    with TestClient(app) as client:
        phone = f"994{random.randint(1000000, 9999999)}"
        reg = client.post("/v1/auth/doctor/register", json={
            "name": "Expiry Recovery",
            "phone": phone,
            "clinic_name": "Expiry Recovery Clinic",
        })
        assert reg.status_code == 200

        first = client.post("/v1/auth/request-otp", json={"phone": phone})
        assert first.status_code == 200

        # Force the exact stale+locked state that used to be unrecoverable.
        db = TestingSessionLocal()
        challenge = db.query(OtpChallenge).filter(OtpChallenge.phone == phone).first()
        challenge.expires_at = datetime.now(timezone.utc) - timedelta(minutes=1)
        challenge.attempts = 5
        db.commit()
        db.close()

        second = client.post("/v1/auth/request-otp", json={"phone": phone})
        assert second.status_code == 200
        new_otp = second.json()["dev_otp"]

        ok = client.post("/v1/auth/verify-otp", json={"phone": phone, "otp": new_otp})
        assert ok.status_code == 200


def test_login_request_otp_does_not_enumerate(monkeypatch):
    """Login request-otp returns an identical status + body for a registered and
    an unregistered phone, and never generates an OTP or sends an SMS for an
    unknown number."""
    # Drop the dev-only DEBUG_OTP_MODE so the response body carries no dev_otp,
    # matching production where the two responses are byte-for-byte identical.
    monkeypatch.delenv("DEBUG_OTP_MODE", raising=False)

    class CapturingSender(SmsSender):
        def __init__(self) -> None:
            self.calls: list[tuple[str, str]] = []

        async def send_otp(self, phone: str, otp: str) -> None:
            self.calls.append((phone, otp))

    sender = CapturingSender()
    app.dependency_overrides[get_sms_sender] = lambda: sender

    registered_phone = f"995{random.randint(1000000, 9999999)}"
    unregistered_phone = f"996{random.randint(1000000, 9999999)}"

    try:
        with TestClient(app) as client:
            reg = client.post("/v1/auth/doctor/register", json={
                "name": "Enum Tester",
                "phone": registered_phone,
                "clinic_name": "Enum Clinic",
            })
            assert reg.status_code == 200

            reg_resp = client.post("/v1/auth/request-otp", json={"phone": registered_phone})
            unreg_resp = client.post("/v1/auth/request-otp", json={"phone": unregistered_phone})

        # Indistinguishable: same status and same body.
        assert reg_resp.status_code == unreg_resp.status_code == 200
        assert reg_resp.json() == unreg_resp.json()
        assert reg_resp.json() == {
            "message": "If this number is registered, an OTP has been sent."
        }

        # The unregistered number triggered no SMS send (only the real account did).
        assert sender.calls == [(registered_phone, "123456")]

        # ...and left no OtpChallenge row behind.
        db = TestingSessionLocal()
        stale = db.query(OtpChallenge).filter(OtpChallenge.phone == unregistered_phone).all()
        db.close()
        assert stale == []
    finally:
        app.dependency_overrides.pop(get_sms_sender, None)
