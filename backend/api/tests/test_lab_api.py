"""End-to-end tests for the lab ordering/results API: order-from-visit,
status lifecycle transitions, result flagging, patient notification,
and clinic/patient isolation.
"""
import os
import sys
from datetime import date, timedelta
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
from src.security import create_access_token
from src import hospital_models  # noqa: F401  (register branches table)
from src.models import Clinic, ClinicStaff, NotificationMessage, Patient, Visit
from src.lab_models import LabTestCatalog

TEST_DB_PATH = "./test_lab_api.db"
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


ctx: dict = {}
client = TestClient(app)


def _seed():
    db = TestingSessionLocal()
    try:
        clinic = Clinic(name="Lab Clinic", address="Salt Lake, Kolkata")
        clinic2 = Clinic(name="Other Clinic", address="Delhi")
        db.add_all([clinic, clinic2])
        db.flush()

        doctor = ClinicStaff(
            clinic_id=clinic.id, role="FrontDesk", phone="doc-lab", name="Dr. Roy",
            permissions={"can_manage_lab_tests": True},
        )
        plain_staff = ClinicStaff(clinic_id=clinic.id, role="FrontDesk", phone="plain-lab", name="No Perms", permissions={})
        staff2 = ClinicStaff(
            clinic_id=clinic2.id, role="FrontDesk", phone="staff2-lab", name="Other Staff",
            permissions={"can_manage_lab_tests": True},
        )
        db.add_all([doctor, plain_staff, staff2])
        db.flush()

        patient = Patient(clinic_id=clinic.id, phone="pa-lab", name="Patient A")
        db.add(patient)
        db.flush()

        visit = Visit(clinic_id=clinic.id, patient_id=patient.id, doctor_id=doctor.id, visit_date=date.today())
        db.add(visit)
        db.flush()

        hb = LabTestCatalog(clinic_id=clinic.id, name="Haemoglobin", reference_range="70-100", unit="g/L", price=200)
        sugar = LabTestCatalog(clinic_id=clinic.id, name="Fasting Sugar", reference_range="70-100", unit="mg/dL", price=150)
        db.add_all([hb, sugar])
        db.flush()

        ctx.clear()
        ctx.update(
            clinic_id=clinic.id, clinic2_id=clinic2.id,
            doctor_id=doctor.id, plain_staff_id=plain_staff.id, staff2_id=staff2.id,
            patient_id=patient.id, visit_id=visit.id,
            hb_id=hb.id, sugar_id=sugar.id,
        )
        db.commit()
    finally:
        db.close()


def setup_function():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    app.dependency_overrides[get_db] = override_get_db
    _seed()


def teardown_function():
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()
    async_engine.sync_engine.dispose()
    if os.path.exists(TEST_DB_PATH):
        os.remove(TEST_DB_PATH)


def staff_token(staff_key: str, clinic_key: str = "clinic_id") -> dict:
    return {"Authorization": "Bearer " + create_access_token(
        {"sub": str(ctx[staff_key]), "sub_type": "staff", "clinic_id": str(ctx[clinic_key]), "role": "staff"},
        expires_delta=timedelta(minutes=15),
    )}


def patient_token(patient_key: str = "patient_id", clinic_key: str = "clinic_id") -> dict:
    return {"Authorization": "Bearer " + create_access_token(
        {"sub": str(ctx[patient_key]), "sub_type": "patient", "clinic_id": str(ctx[clinic_key])},
        expires_delta=timedelta(minutes=15),
    )}


def _create_order(headers=None, **overrides):
    payload = {
        "patient_id": str(ctx["patient_id"]), "visit_id": str(ctx["visit_id"]),
        "test_ids": [str(ctx["hb_id"]), str(ctx["sugar_id"])],
    }
    payload.update(overrides)
    return client.post("/v1/lab/orders", json=payload, headers=headers or staff_token("doctor_id"))


# ═══════════════════════════════════════════════════════════════════════════
# Order creation
# ═══════════════════════════════════════════════════════════════════════════

def test_create_order_from_visit_with_multiple_tests():
    r = _create_order()
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["status"] == "ordered"
    assert len(body["items"]) == 2
    assert {item["test_name"] for item in body["items"]} == {"Haemoglobin", "Fasting Sugar"}


def test_create_order_rejects_invalid_priority():
    r = _create_order(priority="urgent-ish")
    assert r.status_code == 422


def test_create_order_requires_permission():
    r = _create_order(headers=staff_token("plain_staff_id"))
    assert r.status_code == 403


# ═══════════════════════════════════════════════════════════════════════════
# Status lifecycle
# ═══════════════════════════════════════════════════════════════════════════

def test_status_transition_rejects_skipping_sample_collection():
    order_id = _create_order().json()["id"]
    r = client.patch(f"/v1/lab/orders/{order_id}/status", json={"status": "resulted"}, headers=staff_token("doctor_id"))
    assert r.status_code == 400


def test_status_cannot_complete_until_all_items_have_results():
    order_id = _create_order().json()["id"]
    items = client.get(f"/v1/lab/orders/{order_id}", headers=staff_token("doctor_id")).json()["items"]

    client.patch(f"/v1/lab/orders/{order_id}/status", json={"status": "sample_collected"}, headers=staff_token("doctor_id"))
    client.patch(f"/v1/lab/orders/{order_id}/status", json={"status": "in_progress"}, headers=staff_token("doctor_id"))

    # Only one of the two items gets a result.
    client.post(f"/v1/lab/orders/{order_id}/results", json={"results": [{"order_item_id": items[0]["id"], "value": "90"}]}, headers=staff_token("doctor_id"))

    r = client.patch(f"/v1/lab/orders/{order_id}/status", json={"status": "resulted"}, headers=staff_token("doctor_id"))
    assert r.status_code == 400


# ═══════════════════════════════════════════════════════════════════════════
# Result entry + flagging + notification
# ═══════════════════════════════════════════════════════════════════════════

def test_results_compute_flags_and_resulting_notifies_patient():
    order_id = _create_order().json()["id"]
    items = client.get(f"/v1/lab/orders/{order_id}", headers=staff_token("doctor_id")).json()["items"]
    hb_item = next(i for i in items if i["test_name"] == "Haemoglobin")
    sugar_item = next(i for i in items if i["test_name"] == "Fasting Sugar")

    client.patch(f"/v1/lab/orders/{order_id}/status", json={"status": "sample_collected"}, headers=staff_token("doctor_id"))
    client.patch(f"/v1/lab/orders/{order_id}/status", json={"status": "in_progress"}, headers=staff_token("doctor_id"))

    results_payload = {"results": [
        {"order_item_id": hb_item["id"], "value": "160"},  # reference 70-100 -> critical (high)
        {"order_item_id": sugar_item["id"], "value": "90"},  # within range -> normal
    ]}
    r = client.post(f"/v1/lab/orders/{order_id}/results", json=results_payload, headers=staff_token("doctor_id"))
    assert r.status_code == 200, r.text
    result_by_test = {i["test_name"]: i["result"] for i in r.json()["items"]}
    assert result_by_test["Haemoglobin"]["flag"] == "critical"
    assert result_by_test["Fasting Sugar"]["flag"] == "normal"

    r = client.patch(f"/v1/lab/orders/{order_id}/status", json={"status": "resulted"}, headers=staff_token("doctor_id"))
    assert r.status_code == 200, r.text

    db = TestingSessionLocal()
    try:
        messages = db.query(NotificationMessage).filter(NotificationMessage.patient_id == ctx["patient_id"]).all()
        assert len(messages) == 1
        assert "lab result" in messages[0].title.lower()
    finally:
        db.close()


# ═══════════════════════════════════════════════════════════════════════════
# Isolation
# ═══════════════════════════════════════════════════════════════════════════

def test_other_clinic_staff_cannot_access_order():
    order_id = _create_order().json()["id"]
    r = client.get(f"/v1/lab/orders/{order_id}", headers=staff_token("staff2_id", clinic_key="clinic2_id"))
    assert r.status_code == 404


def test_patient_sees_only_their_own_orders():
    _create_order()
    r = client.get("/v1/lab/orders", headers=patient_token())
    assert r.status_code == 200
    orders = r.json()
    assert len(orders) == 1
    assert orders[0]["patient_id"] == str(ctx["patient_id"])
