"""Stripe webhook idempotency.

The handler dedups on event id via processed_stripe_events, so a redelivered
payment_intent.succeeded reconciles the payment exactly once. Signature
verification is mocked (stripe.Webhook.construct_event) so no real Stripe
secrets or network are needed.
"""
import os
import sys
from decimal import Decimal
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
from src.models import Clinic, Patient, InvoiceRecord

TEST_DB_PATH = "./test_billing_webhook.db"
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


WEBHOOK_URL = "/v1/invoices/webhook/stripe"


@pytest.fixture(autouse=True)
def setup_teardown(monkeypatch):
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    app.dependency_overrides[get_db] = override_get_db
    # _stripe_client() needs a secret key; the webhook needs a webhook secret.
    monkeypatch.setenv("STRIPE_SECRET_KEY", "sk_test_dummy")
    monkeypatch.setenv("STRIPE_WEBHOOK_SECRET", "whsec_dummy")
    yield
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()
    async_engine.sync_engine.dispose()
    if os.path.exists(TEST_DB_PATH):
        try:
            os.remove(TEST_DB_PATH)
        except OSError:
            pass


def _seed_invoice(total="200.00"):
    db = TestingSessionLocal()
    clinic = Clinic(id=uuid4(), name="Webhook Clinic")
    patient = Patient(id=uuid4(), clinic_id=clinic.id, name="Payer", phone=f"+1888{uuid4().int % 10000000:07d}")
    invoice = InvoiceRecord(
        id=uuid4(), clinic_id=clinic.id, patient_id=patient.id,
        total_amount=Decimal(total), paid_amount=Decimal("0.00"), status="issued",
    )
    db.add_all([clinic, patient, invoice])
    db.commit()
    invoice_id = invoice.id
    db.close()
    return invoice_id


def _paid_amount(invoice_id) -> float:
    db = TestingSessionLocal()
    inv = db.get(InvoiceRecord, invoice_id)
    amount, status_ = float(inv.paid_amount), inv.status
    db.close()
    return amount, status_


def _succeeded_event(event_id, invoice_id, amount_received):
    return {
        "id": event_id,
        "type": "payment_intent.succeeded",
        "data": {"object": {"metadata": {"invoice_id": str(invoice_id)}, "amount_received": amount_received}},
    }


def _install_construct_event(monkeypatch, holder):
    import stripe

    def _fake(payload, signature, secret):
        result = holder["event"]
        if isinstance(result, Exception):
            raise result
        return result

    monkeypatch.setattr(stripe.Webhook, "construct_event", staticmethod(_fake))


def test_redelivered_event_applies_payment_only_once(monkeypatch):
    invoice_id = _seed_invoice("200.00")
    holder = {"event": _succeeded_event("evt_dup_1", invoice_id, 10000)}  # 100.00
    _install_construct_event(monkeypatch, holder)

    with TestClient(app) as client:
        first = client.post(WEBHOOK_URL, content=b"{}", headers={"stripe-signature": "sig"})
        assert first.status_code == 200
        assert first.json() == {"received": True}
        assert _paid_amount(invoice_id) == (100.0, "partially_paid")

        # Redeliver the SAME event id: must not add a second 100.00.
        second = client.post(WEBHOOK_URL, content=b"{}", headers={"stripe-signature": "sig"})
        assert second.status_code == 200
        assert _paid_amount(invoice_id) == (100.0, "partially_paid")


def test_different_event_id_still_applies(monkeypatch):
    invoice_id = _seed_invoice("200.00")
    holder = {"event": _succeeded_event("evt_a", invoice_id, 10000)}
    _install_construct_event(monkeypatch, holder)

    with TestClient(app) as client:
        client.post(WEBHOOK_URL, content=b"{}", headers={"stripe-signature": "sig"})
        assert _paid_amount(invoice_id) == (100.0, "partially_paid")

        # A genuinely different event id reconciles the remaining balance.
        holder["event"] = _succeeded_event("evt_b", invoice_id, 10000)
        client.post(WEBHOOK_URL, content=b"{}", headers={"stripe-signature": "sig"})
        assert _paid_amount(invoice_id) == (200.0, "paid")


def test_invalid_signature_returns_400(monkeypatch):
    invoice_id = _seed_invoice("200.00")
    holder = {"event": ValueError("bad signature")}
    _install_construct_event(monkeypatch, holder)

    with TestClient(app) as client:
        resp = client.post(WEBHOOK_URL, content=b"{}", headers={"stripe-signature": "bad"})
        assert resp.status_code == 400
        assert resp.json()["detail"] == "Invalid webhook signature"

    # Nothing was applied.
    assert _paid_amount(invoice_id) == (0.0, "issued")
