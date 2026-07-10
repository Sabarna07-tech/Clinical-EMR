"""One happy-path integration test per persona, covering flows not otherwise
exercised end-to-end elsewhere in the suite:

- doctor: create a visit -> write a prescription -> sign it
- patient: book an appointment -> staff raises an invoice -> pay it

test_e2e_doctor_flow.py, despite its name, only covers doctor register/login;
no other test file drives visits/prescriptions/billing together.
"""
import random
import sys
from datetime import date, timedelta
from pathlib import Path
from uuid import uuid4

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
from src.security import create_access_token

TEST_DB_PATH = "./test_persona_integration_flows.db"
TEST_DATABASE_URL = f"sqlite:///{TEST_DB_PATH}"

engine = create_engine(TEST_DATABASE_URL, connect_args={"check_same_thread": False})
async_engine = create_async_engine(
    TEST_DATABASE_URL.replace("sqlite:///", "sqlite+aiosqlite:///"), poolclass=NullPool
)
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
    import os
    if os.path.exists(TEST_DB_PATH):
        os.remove(TEST_DB_PATH)


def _register_doctor(client: TestClient) -> dict:
    phone = f"9{random.randint(100000000, 999999999)}"
    resp = client.post("/v1/auth/doctor/register", json={
        "name": "Dr. Persona Flow",
        "phone": phone,
        "clinic_name": "Persona Flow Clinic",
    })
    assert resp.status_code == 200
    return resp.json()


def test_doctor_visit_to_prescription_sign_flow():
    """Doctor: create a patient, log a visit, write a prescription, sign it."""
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id = doctor["clinic_id"]
        doctor_id = doctor["id"]

        patient_resp = client.post("/v1/patients/", json={
            "clinic_id": clinic_id,
            "phone": f"98{random.randint(10000000, 99999999)}",
            "name": "Visit Flow Patient",
        }, headers=headers)
        assert patient_resp.status_code == 201
        patient_id = patient_resp.json()["id"]

        visit_resp = client.post("/v1/visits", json={
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "doctor_id": doctor_id,
            "visit_date": str(date.today()),
            "chief_complaint": "Fever and cough",
        }, headers=headers)
        assert visit_resp.status_code == 201
        visit_id = visit_resp.json()["id"]

        rx_resp = client.post("/v1/prescriptions/", json={
            "clinic_id": clinic_id,
            "visit_id": visit_id,
            "patient_id": patient_id,
            "doctor_id": doctor_id,
            "instructions": "Take after food",
            "items": [
                {"medicine_name": "Paracetamol 500mg", "dosage": "1 tab", "frequency": "TDS", "duration": "5 days"},
            ],
        }, headers=headers)
        assert rx_resp.status_code == 201
        rx_body = rx_resp.json()
        assert rx_body["status"] == "draft"
        order_id = rx_body["id"]

        sign_resp = client.patch(f"/v1/prescriptions/{order_id}/sign", headers=headers)
        assert sign_resp.status_code == 200
        signed = sign_resp.json()
        assert signed["status"] == "signed"
        assert signed["signed_by"] == doctor_id
        assert signed["signed_at"] is not None
        assert signed["content_hash"]


def test_patient_book_appointment_then_staff_creates_and_pays_invoice():
    """Patient books an appointment; staff raises an invoice for the visit and
    records full payment against it."""
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        staff_headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id = doctor["clinic_id"]
        doctor_id = doctor["id"]

        patient_resp = client.post("/v1/patients/", json={
            "clinic_id": clinic_id,
            "phone": f"97{random.randint(10000000, 99999999)}",
            "name": "Billing Flow Patient",
        }, headers=staff_headers)
        assert patient_resp.status_code == 201
        patient_id = patient_resp.json()["id"]

        # The patient books their own appointment (patient-scoped token, no OTP
        # roundtrip needed here — this test targets the booking-to-payment
        # integration, not OTP delivery, which is covered elsewhere).
        patient_token = create_access_token(
            {"sub": patient_id, "sub_type": "patient", "clinic_id": clinic_id}
        )
        patient_headers = {"Authorization": f"Bearer {patient_token}"}

        appt_resp = client.post("/v1/appointments/", json={
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "doctor_id": doctor_id,
            "appointment_date": str(date.today() + timedelta(days=1)),
            "appointment_time": "10:30",
            "reason": "Consultation",
        }, headers=patient_headers)
        assert appt_resp.status_code == 201
        assert appt_resp.json()["patient_id"] == patient_id

        invoice_resp = client.post("/v1/invoices/", json={
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "notes": "Consultation fee",
            "line_items": [
                {"description": "Consultation", "quantity": 1, "unit_price": 500.0},
            ],
        }, headers=staff_headers)
        assert invoice_resp.status_code == 201
        invoice = invoice_resp.json()
        assert invoice["status"] == "draft"
        assert invoice["total_amount"] == 500.0
        invoice_id = invoice["id"]

        pay_resp = client.patch(
            f"/v1/invoices/{invoice_id}/pay",
            json={"amount": 500.0, "payment_method": "cash"},
            headers=staff_headers,
        )
        assert pay_resp.status_code == 200
        paid = pay_resp.json()
        assert paid["status"] == "paid"
        assert paid["paid_amount"] == 500.0

        # Paying an already-fully-paid invoice again is rejected, not silently
        # double-counted.
        repeat_pay_resp = client.patch(
            f"/v1/invoices/{invoice_id}/pay",
            json={"amount": 100.0, "payment_method": "cash"},
            headers=staff_headers,
        )
        assert repeat_pay_resp.status_code == 400
