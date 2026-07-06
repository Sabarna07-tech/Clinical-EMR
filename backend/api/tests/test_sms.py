"""SMS OTP delivery tests.

Covers the pluggable sender: mock logging, provider selection, that
generate_and_store_otp hands the generated OTP to the configured sender, and
that a send failure surfaces one generic error (no OTP / enumeration leak).

Async code is driven via asyncio.run (no pytest-asyncio in this project). OTP
value assertions avoid depending on DEBUG_OTP_MODE, which another test module
sets process-wide.
"""
import asyncio
import logging
import sys
from pathlib import Path
from uuid import uuid4

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, select
from sqlalchemy.orm import sessionmaker
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.database import Base, get_db
from src.main import app
from src.models import Clinic, ClinicStaff, OtpChallenge
from src.routers.auth import generate_and_store_otp
from src.sms import (
    MockSmsSender,
    Msg91SmsSender,
    SmsSender,
    SmsSendError,
    TwilioSmsSender,
    get_sms_sender,
)

TEST_DB_PATH = "./test_sms.db"
TEST_DATABASE_URL = f"sqlite:///{TEST_DB_PATH}"

sync_engine = create_engine(TEST_DATABASE_URL, connect_args={"check_same_thread": False})
SyncSession = sessionmaker(autocommit=False, autoflush=False, bind=sync_engine)
async_engine = create_async_engine(
    TEST_DATABASE_URL.replace("sqlite:///", "sqlite+aiosqlite:///"), poolclass=NullPool
)
AsyncSession = async_sessionmaker(bind=async_engine, expire_on_commit=False)


async def _override_get_db():
    async with AsyncSession() as db:
        yield db


class CapturingSender(SmsSender):
    def __init__(self) -> None:
        self.calls: list[tuple[str, str]] = []

    async def send_otp(self, phone: str, otp: str) -> None:
        self.calls.append((phone, otp))


class RaisingSender(SmsSender):
    async def send_otp(self, phone: str, otp: str) -> None:
        raise SmsSendError("provider unavailable")


@pytest.fixture()
def sms_db():
    Base.metadata.drop_all(bind=sync_engine)
    Base.metadata.create_all(bind=sync_engine)
    yield
    app.dependency_overrides.pop(get_sms_sender, None)
    app.dependency_overrides.pop(get_db, None)
    Base.metadata.drop_all(bind=sync_engine)
    sync_engine.dispose()
    async_engine.sync_engine.dispose()
    if Path(TEST_DB_PATH).exists():
        try:
            Path(TEST_DB_PATH).unlink()
        except OSError:
            pass


# ── Provider selection & mock behavior (no DB) ────────────────────────────────

def test_get_sms_sender_selects_provider(monkeypatch):
    monkeypatch.setenv("SMS_PROVIDER", "mock")
    assert isinstance(get_sms_sender(), MockSmsSender)
    monkeypatch.setenv("SMS_PROVIDER", "msg91")
    assert isinstance(get_sms_sender(), Msg91SmsSender)
    monkeypatch.setenv("SMS_PROVIDER", "twilio")
    assert isinstance(get_sms_sender(), TwilioSmsSender)
    monkeypatch.delenv("SMS_PROVIDER", raising=False)
    assert isinstance(get_sms_sender(), MockSmsSender)  # default


def test_mock_sender_logs_masked_otp(monkeypatch, caplog):
    monkeypatch.delenv("ENV", raising=False)  # non-production
    with caplog.at_level(logging.INFO, logger="src.sms"):
        asyncio.run(MockSmsSender().send_otp("+15551234590", "654321"))
    assert "MOCK SMS: OTP for" in caplog.text
    assert "**90" in caplog.text          # phone masked to last 2 digits
    assert "654321" in caplog.text        # dev sees the code


def test_mock_sender_suppresses_otp_in_production(monkeypatch, caplog):
    monkeypatch.setenv("ENV", "production")
    with caplog.at_level(logging.INFO, logger="src.sms"):
        asyncio.run(MockSmsSender().send_otp("+15551234590", "654321"))
    assert "654321" not in caplog.text            # never log the OTP in prod
    assert "suppressed in production" in caplog.text


# ── generate_and_store_otp delivery wiring ────────────────────────────────────

def test_generate_and_store_otp_delivers_generated_code(sms_db):
    fake = CapturingSender()

    async def _do():
        async with AsyncSession() as db:
            return await generate_and_store_otp("+15551230099", "login", db, fake)

    otp = asyncio.run(_do())
    # The sender receives exactly the phone + the generated code (whatever it is).
    assert fake.calls == [("+15551230099", otp)]

    # And the challenge was persisted.
    s = SyncSession()
    row = s.execute(
        select(OtpChallenge).filter(OtpChallenge.phone == "+15551230099")
    ).scalars().first()
    s.close()
    assert row is not None


def test_dev_fallback_uses_123456(sms_db, monkeypatch):
    monkeypatch.delenv("ENV", raising=False)
    monkeypatch.delenv("DEBUG_OTP_MODE", raising=False)
    fake = CapturingSender()

    async def _do():
        async with AsyncSession() as db:
            return await generate_and_store_otp("+15551230100", "login", db, fake)

    otp = asyncio.run(_do())
    assert otp == "123456"
    assert fake.calls == [("+15551230100", "123456")]


def test_send_failure_is_generic_for_every_phone(sms_db, monkeypatch):
    monkeypatch.delenv("DEBUG_OTP_MODE", raising=False)  # so the dev code is 123456

    async def _call(phone):
        async with AsyncSession() as db:
            await generate_and_store_otp(phone, "login", db, RaisingSender())

    details = []
    for phone in ("+15551110001", "+15559990002"):
        with pytest.raises(HTTPException) as exc:
            asyncio.run(_call(phone))
        assert exc.value.status_code == 502
        details.append(exc.value.detail)

    assert details[0] == details[1]                 # identical for any phone
    assert details[0] == "Could not send OTP, please try again."
    assert "123456" not in details[0]               # no OTP leaked


# ── Endpoint surfaces the generic failure (single rate-limited call) ──────────

def test_request_otp_endpoint_surfaces_generic_failure(sms_db, monkeypatch):
    monkeypatch.delenv("DEBUG_OTP_MODE", raising=False)
    s = SyncSession()
    clinic = Clinic(id=uuid4(), name="SMS Clinic")
    staff = ClinicStaff(
        id=uuid4(), clinic_id=clinic.id, phone="+15550007777",
        name="Doc", role="Doctor", is_active=True,
    )
    s.add_all([clinic, staff])
    s.commit()
    s.close()

    app.dependency_overrides[get_db] = _override_get_db
    app.dependency_overrides[get_sms_sender] = lambda: RaisingSender()

    with TestClient(app) as client:
        resp = client.post("/v1/auth/request-otp", json={"phone": "+15550007777"})

    assert resp.status_code == 502
    assert resp.json()["detail"] == "Could not send OTP, please try again."
    assert "dev_otp" not in resp.text
    assert "123456" not in resp.text
