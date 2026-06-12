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
    app.dependency_overrides[get_db] = override_get_db
    yield
    app.dependency_overrides.clear()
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
