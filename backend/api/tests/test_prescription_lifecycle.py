"""Prescription revise/resend/dispense, and invoice pay/cancel, must return a
fully-serialized response (including the nested relationship the response
schema declares) rather than crashing on a stale/expired relationship after a
bare `db.refresh()`.

Each test asserts the nested field is actually present in the body — that's
the part that would have raised `MissingGreenlet` before the fix; asserting
only the status code would not have caught it.
"""
import random
import sys
from datetime import date
from pathlib import Path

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

TEST_DB_PATH = "./test_prescription_lifecycle.db"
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
        "name": "Dr. Rx Lifecycle",
        "phone": phone,
        "clinic_name": "Rx Lifecycle Clinic",
    })
    assert resp.status_code == 200
    return resp.json()


def _setup_patient_and_visit(client: TestClient, headers: dict, clinic_id: str, doctor_id: str) -> tuple[str, str]:
    patient_resp = client.post("/v1/patients/", json={
        "clinic_id": clinic_id,
        "phone": f"98{random.randint(10000000, 99999999)}",
        "name": "Rx Lifecycle Patient",
    }, headers=headers)
    assert patient_resp.status_code == 201
    patient_id = patient_resp.json()["id"]

    visit_resp = client.post("/v1/visits", json={
        "clinic_id": clinic_id,
        "patient_id": patient_id,
        "doctor_id": doctor_id,
        "visit_date": str(date.today()),
        "chief_complaint": "Follow-up",
    }, headers=headers)
    assert visit_resp.status_code == 201
    return patient_id, visit_resp.json()["id"]


def _create_draft_prescription(client: TestClient, headers: dict, clinic_id: str, patient_id: str, visit_id: str, doctor_id: str) -> dict:
    resp = client.post("/v1/prescriptions/", json={
        "clinic_id": clinic_id,
        "visit_id": visit_id,
        "patient_id": patient_id,
        "doctor_id": doctor_id,
        "instructions": "Take after food",
        "items": [
            {"medicine_name": "Amoxicillin 500mg", "dosage": "1 cap", "frequency": "BD", "duration": "7 days"},
        ],
    }, headers=headers)
    assert resp.status_code == 201
    return resp.json()


def test_revise_prescription_serializes_items_and_supersedes_parent():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        original = _create_draft_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id)
        order_id = original["id"]

        revise_resp = client.post(f"/v1/prescriptions/{order_id}/revise", json={
            "clinic_id": clinic_id,
            "visit_id": visit_id,
            "patient_id": patient_id,
            "doctor_id": doctor_id,
            "instructions": "Revised: take before food",
            "items": [
                {"medicine_name": "Azithromycin 250mg", "dosage": "1 tab", "frequency": "OD", "duration": "3 days"},
            ],
        }, headers=headers)

        assert revise_resp.status_code == 201
        revised = revise_resp.json()
        # This is the part that would have crashed (MissingGreenlet) before the
        # fix: items is a relationship, not a plain column.
        assert len(revised["items"]) == 1
        assert revised["items"][0]["medicine_name"] == "Azithromycin 250mg"
        assert revised["version"] == original["version"] + 1
        assert revised["parent_id"] == order_id
        assert revised["status"] == "draft"

        # The parent is superseded, not left dangling as an active draft.
        parent_resp = client.get(f"/v1/prescriptions/{order_id}", headers=headers)
        assert parent_resp.status_code == 200
        assert parent_resp.json()["status"] == "cancelled"


def test_resend_to_pharmacy_serializes_items():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        order = _create_draft_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id)
        order_id = order["id"]

        sign_resp = client.patch(f"/v1/prescriptions/{order_id}/sign", headers=headers)
        assert sign_resp.status_code == 200

        resend_resp = client.patch(f"/v1/prescriptions/{order_id}/resend", headers=headers)
        assert resend_resp.status_code == 200
        body = resend_resp.json()
        assert len(body["items"]) == 1
        assert body["items"][0]["medicine_name"] == "Amoxicillin 500mg"
        assert body["status"] == "sent_to_pharmacy"
        assert body["pharmacy_status"] == "sent_to_pharmacy"


def test_dispense_prescription_serializes_items():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        order = _create_draft_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id)
        order_id = order["id"]

        sign_resp = client.patch(f"/v1/prescriptions/{order_id}/sign", headers=headers)
        assert sign_resp.status_code == 200

        dispense_resp = client.patch(f"/v1/prescriptions/{order_id}/dispense", headers=headers)
        assert dispense_resp.status_code == 200
        body = dispense_resp.json()
        assert len(body["items"]) == 1
        assert body["status"] == "dispensed"
        assert body["pharmacy_status"] == "dispensed"


def test_prescription_cross_clinic_access_is_not_found():
    """A staff member from Clinic B must not be able to revise/resend/dispense
    Clinic A's prescription by guessing its ID."""
    with TestClient(app) as client:
        doctor_a = _register_doctor(client)
        headers_a = {"Authorization": f"Bearer {doctor_a['access_token']}"}
        clinic_a, doctor_a_id = doctor_a["clinic_id"], doctor_a["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers_a, clinic_a, doctor_a_id)
        order = _create_draft_prescription(client, headers_a, clinic_a, patient_id, visit_id, doctor_a_id)
        order_id = order["id"]

        doctor_b = _register_doctor(client)
        headers_b = {"Authorization": f"Bearer {doctor_b['access_token']}"}

        assert client.patch(f"/v1/prescriptions/{order_id}/sign", headers=headers_b).status_code == 404
        assert client.patch(f"/v1/prescriptions/{order_id}/resend", headers=headers_b).status_code == 404
        assert client.patch(f"/v1/prescriptions/{order_id}/dispense", headers=headers_b).status_code == 404


# ---------------------------------------------------------------------------
# Same bug class, found during the sweep: pay_invoice/cancel_invoice also
# returned their ORM object after a bare db.refresh(), which expires the
# line_items relationship InvoiceResponse serializes.
# ---------------------------------------------------------------------------

def test_pay_invoice_serializes_line_items():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, _ = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        invoice_resp = client.post("/v1/invoices/", json={
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "line_items": [{"description": "Consultation", "quantity": 1, "unit_price": 500.0}],
        }, headers=headers)
        assert invoice_resp.status_code == 201
        invoice_id = invoice_resp.json()["id"]

        pay_resp = client.patch(f"/v1/invoices/{invoice_id}/pay", json={
            "amount": 500.0, "payment_method": "cash",
        }, headers=headers)
        assert pay_resp.status_code == 200
        body = pay_resp.json()
        assert len(body["line_items"]) == 1
        assert body["status"] == "paid"


def test_cancel_invoice_serializes_line_items():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, _ = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        invoice_resp = client.post("/v1/invoices/", json={
            "clinic_id": clinic_id,
            "patient_id": patient_id,
            "line_items": [{"description": "Consultation", "quantity": 1, "unit_price": 300.0}],
        }, headers=headers)
        assert invoice_resp.status_code == 201
        invoice_id = invoice_resp.json()["id"]

        cancel_resp = client.patch(f"/v1/invoices/{invoice_id}/cancel", headers=headers)
        assert cancel_resp.status_code == 200
        body = cancel_resp.json()
        assert len(body["line_items"]) == 1
        assert body["status"] == "cancelled"
