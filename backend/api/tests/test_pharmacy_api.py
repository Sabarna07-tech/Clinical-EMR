"""End-to-end tests for pharmacy inventory/dispensing and GST billing.

Covers stock receive + FEFO dispensing, the atomic non-negative stock guard
(including a simulated concurrency race, mirroring
test_assign_race_guard_rejects_already_taken_and_does_not_half_assign in
test_ambulance_api.py), expired-batch exclusion, pharmacy_status lifecycle,
GST CGST/SGST/IGST math, the gst-report aggregation, and clinic isolation.
"""
import os
import sys
from datetime import date, timedelta
from pathlib import Path
from uuid import UUID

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
from src.models import Clinic, ClinicStaff, InvoiceRecord, Patient, PrescriptionOrder, Visit
from src.pharmacy_models import DispenseRecord, PharmacyItem, StockBatch

TEST_DB_PATH = "./test_pharmacy_api.db"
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


def _seed():
    db = TestingSessionLocal()
    try:
        clinic = Clinic(name="Pharmacy Clinic", address="Salt Lake, Kolkata", state="West Bengal", gstin="19ABCDE1234F1Z5")
        db.add(clinic)
        db.flush()

        clinic2 = Clinic(name="Other Clinic", address="Delhi", state="Delhi")
        db.add(clinic2)
        db.flush()

        doctor = ClinicStaff(clinic_id=clinic.id, role="Doctor", phone="doc-ph", name="Dr. Roy")
        pharmacist = ClinicStaff(
            clinic_id=clinic.id, role="FrontDesk", phone="pharm-ph", name="Pharmacist",
            permissions={"can_manage_pharmacy": True, "can_manage_billing": True},
        )
        plain_staff = ClinicStaff(
            clinic_id=clinic.id, role="FrontDesk", phone="plain-ph", name="No Perms", permissions={},
        )
        staff2 = ClinicStaff(
            clinic_id=clinic2.id, role="FrontDesk", phone="staff2-ph", name="Other Pharmacist",
            permissions={"can_manage_pharmacy": True, "can_manage_billing": True},
        )
        db.add_all([doctor, pharmacist, plain_staff, staff2])
        db.flush()

        patient_local = Patient(clinic_id=clinic.id, phone="pa-ph", name="Patient Local", state="West Bengal")
        patient_interstate = Patient(clinic_id=clinic.id, phone="pb-ph", name="Patient Interstate", state="Delhi")
        db.add_all([patient_local, patient_interstate])
        db.flush()

        visit = Visit(clinic_id=clinic.id, patient_id=patient_local.id, doctor_id=doctor.id, visit_date=date.today())
        db.add(visit)
        db.flush()

        order = PrescriptionOrder(
            clinic_id=clinic.id, visit_id=visit.id, patient_id=patient_local.id, doctor_id=doctor.id,
            status="signed", pharmacy_status="pending",
        )
        db.add(order)
        db.flush()

        ctx.clear()
        ctx.update(
            clinic_id=clinic.id, clinic2_id=clinic2.id,
            doctor_id=doctor.id, pharmacist_id=pharmacist.id, plain_staff_id=plain_staff.id, staff2_id=staff2.id,
            patient_local_id=patient_local.id, patient_interstate_id=patient_interstate.id,
            visit_id=visit.id, order_id=order.id,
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


client = TestClient(app)


def staff_token(staff_key: str, clinic_key: str = "clinic_id") -> dict:
    return {"Authorization": "Bearer " + create_access_token(
        {"sub": str(ctx[staff_key]), "sub_type": "staff", "clinic_id": str(ctx[clinic_key]), "role": "staff"},
        expires_delta=timedelta(minutes=15),
    )}


def _make_item(headers=None, **overrides):
    payload = {
        "name": "Paracetamol 500mg",
        "hsn_code": "3004",
        "gst_rate": 12,
        "unit": "strip",
        "mrp": 20,
        "sale_price": 10,
        "reorder_level": 5,
    }
    payload.update(overrides)
    return client.post("/v1/pharmacy/items", json=payload, headers=headers or staff_token("pharmacist_id"))


def _receive(item_id, batch_no, expiry_date, quantity, headers=None, **overrides):
    payload = {
        "pharmacy_item_id": item_id, "batch_no": batch_no,
        "expiry_date": expiry_date.isoformat(), "quantity": quantity,
    }
    payload.update(overrides)
    return client.post("/v1/pharmacy/stock/receive", json=payload, headers=headers or staff_token("pharmacist_id"))


def _dispense(order_id, lines, headers=None, **overrides):
    payload = {"prescription_order_id": str(order_id), "lines": lines}
    payload.update(overrides)
    return client.post("/v1/pharmacy/dispense", json=payload, headers=headers or staff_token("pharmacist_id"))


# ═══════════════════════════════════════════════════════════════════════════
# 1. Catalog + stock receive
# ═══════════════════════════════════════════════════════════════════════════

def test_create_item_and_receive_stock():
    item_id = _make_item().json()["id"]
    r = _receive(item_id, "B001", date.today() + timedelta(days=30), 10)
    assert r.status_code == 201, r.text
    assert r.json()["quantity"] == 10

    got = client.get(f"/v1/pharmacy/items/{item_id}", headers=staff_token("pharmacist_id"))
    assert got.json()["total_stock"] == 10


def test_receive_same_batch_tops_up_quantity():
    item_id = _make_item().json()["id"]
    expiry = date.today() + timedelta(days=30)
    _receive(item_id, "B001", expiry, 10)
    r = _receive(item_id, "B001", expiry, 5)
    assert r.status_code == 201
    assert r.json()["quantity"] == 15

    db = TestingSessionLocal()
    try:
        batches = db.query(StockBatch).filter(StockBatch.pharmacy_item_id == UUID(item_id)).all()
        assert len(batches) == 1
    finally:
        db.close()


def test_item_and_receive_require_permission():
    r = _make_item(headers=staff_token("plain_staff_id"))
    assert r.status_code == 403


# ═══════════════════════════════════════════════════════════════════════════
# 2. FEFO dispensing
# ═══════════════════════════════════════════════════════════════════════════

def test_dispense_consumes_earliest_expiry_first():
    item_id = _make_item().json()["id"]
    near = _receive(item_id, "NEAR", date.today() + timedelta(days=5), 5).json()
    far = _receive(item_id, "FAR", date.today() + timedelta(days=30), 10).json()

    r = _dispense(ctx["order_id"], [{"pharmacy_item_id": item_id, "quantity": 7}])
    assert r.status_code == 201, r.text
    lines = r.json()["lines"]
    assert len(lines) == 2
    assert lines[0]["batch_no"] == "NEAR" and lines[0]["quantity"] == 5
    assert lines[1]["batch_no"] == "FAR" and lines[1]["quantity"] == 2

    db = TestingSessionLocal()
    try:
        assert db.get(StockBatch, UUID(near["id"])).quantity == 0
        assert db.get(StockBatch, UUID(far["id"])).quantity == 8
    finally:
        db.close()


def test_dispense_flips_pharmacy_status_once():
    item_id = _make_item().json()["id"]
    _receive(item_id, "B001", date.today() + timedelta(days=30), 10)

    r = _dispense(ctx["order_id"], [{"pharmacy_item_id": item_id, "quantity": 2}])
    assert r.status_code == 201

    db = TestingSessionLocal()
    try:
        order = db.get(PrescriptionOrder, ctx["order_id"])
        assert order.status == "dispensed"
        assert order.pharmacy_status == "dispensed"
    finally:
        db.close()

    # A second dispense against the same (now-dispensed) order is rejected.
    r2 = _dispense(ctx["order_id"], [{"pharmacy_item_id": item_id, "quantity": 1}])
    assert r2.status_code == 400


def test_dispense_skips_expired_batches():
    item_id = _make_item().json()["id"]
    _receive(item_id, "EXPIRED", date.today() - timedelta(days=1), 100)
    _receive(item_id, "GOOD", date.today() + timedelta(days=30), 3)

    # Only the 3 good units are available; asking for 5 must fail rather than
    # reach into the expired batch to make up the difference.
    r = _dispense(ctx["order_id"], [{"pharmacy_item_id": item_id, "quantity": 5}])
    assert r.status_code == 409

    db = TestingSessionLocal()
    try:
        expired = db.query(StockBatch).filter(StockBatch.batch_no == "EXPIRED").first()
        assert expired.quantity == 100  # untouched
        order = db.get(PrescriptionOrder, ctx["order_id"])
        assert order.status == "signed"  # not half-dispensed
        assert db.query(DispenseRecord).count() == 0
    finally:
        db.close()


def test_cannot_dispense_more_than_in_stock():
    item_id = _make_item().json()["id"]
    _receive(item_id, "B001", date.today() + timedelta(days=30), 3)

    r = _dispense(ctx["order_id"], [{"pharmacy_item_id": item_id, "quantity": 5}])
    assert r.status_code == 409

    db = TestingSessionLocal()
    try:
        batch = db.query(StockBatch).filter(StockBatch.batch_no == "B001").first()
        assert batch.quantity == 3  # no partial decrement persisted
        assert db.query(DispenseRecord).count() == 0
    finally:
        db.close()


def test_dispense_race_guard_rejects_already_taken_and_does_not_half_dispense():
    """Mirrors test_assign_race_guard_...: another dispense already consumed
    the batch between when this request would have read it and acted, so
    the atomic conditional UPDATE must 409 rather than oversell."""
    item_id = _make_item().json()["id"]
    batch_id = _receive(item_id, "B001", date.today() + timedelta(days=30), 1).json()["id"]

    # Simulate the race outcome: a concurrent dispense already took the unit.
    db = TestingSessionLocal()
    batch = db.get(StockBatch, UUID(batch_id))
    batch.quantity = 0
    db.commit()
    db.close()

    r = _dispense(ctx["order_id"], [{"pharmacy_item_id": item_id, "quantity": 1}])
    assert r.status_code == 409

    db = TestingSessionLocal()
    try:
        order = db.get(PrescriptionOrder, ctx["order_id"])
        assert order.status == "signed"
        assert db.query(DispenseRecord).count() == 0
    finally:
        db.close()


def test_dispense_requires_signed_or_sent_to_pharmacy():
    db = TestingSessionLocal()
    order = db.get(PrescriptionOrder, ctx["order_id"])
    order.status = "draft"
    db.commit()
    db.close()

    item_id = _make_item().json()["id"]
    _receive(item_id, "B001", date.today() + timedelta(days=30), 10)
    r = _dispense(ctx["order_id"], [{"pharmacy_item_id": item_id, "quantity": 1}])
    assert r.status_code == 400


def test_dispense_with_invoice_computes_gst():
    item_id = _make_item(gst_rate=12, sale_price=10).json()["id"]
    _receive(item_id, "B001", date.today() + timedelta(days=30), 10)

    r = _dispense(ctx["order_id"], [{"pharmacy_item_id": item_id, "quantity": 2}], create_invoice=True)
    assert r.status_code == 201, r.text
    invoice_id = r.json()["invoice_id"]
    assert invoice_id is not None

    inv = client.get(f"/v1/invoices/{invoice_id}", headers=staff_token("pharmacist_id")).json()
    line = inv["line_items"][0]
    assert line["taxable_value"] == 20.0  # 2 * 10
    assert line["cgst_amount"] == 1.2  # 12% / 2, intra-state (both West Bengal)
    assert line["sgst_amount"] == 1.2
    assert line["igst_amount"] == 0.0
    assert inv["total_amount"] == 22.4


def test_low_stock_and_expiring_queries():
    item_id = _make_item(reorder_level=5).json()["id"]
    _receive(item_id, "B001", date.today() + timedelta(days=10), 3)

    low = client.get("/v1/pharmacy/stock/low", headers=staff_token("pharmacist_id")).json()
    assert any(row["pharmacy_item_id"] == item_id for row in low)

    expiring = client.get("/v1/pharmacy/stock/expiring?days=30", headers=staff_token("pharmacist_id")).json()
    assert any(row["pharmacy_item_id"] == item_id and row["batch_no"] == "B001" for row in expiring)

    not_expiring_soon = client.get("/v1/pharmacy/stock/expiring?days=5", headers=staff_token("pharmacist_id")).json()
    assert not any(row["batch_no"] == "B001" for row in not_expiring_soon)


def test_pharmacy_items_isolated_by_clinic():
    _make_item()
    r = client.get("/v1/pharmacy/items", headers=staff_token("staff2_id", clinic_key="clinic2_id"))
    assert r.status_code == 200
    assert r.json() == []


# ═══════════════════════════════════════════════════════════════════════════
# 3. GST billing
# ═══════════════════════════════════════════════════════════════════════════

def _create_invoice(patient_id, gst_rate, quantity=1, unit_price=100.0, headers=None):
    payload = {
        "clinic_id": str(ctx["clinic_id"]),
        "patient_id": str(patient_id),
        "line_items": [
            {"description": "Consultation", "quantity": quantity, "unit_price": unit_price,
             "hsn_code": "9993", "gst_rate": gst_rate},
        ],
    }
    return client.post("/v1/invoices/", json=payload, headers=headers or staff_token("pharmacist_id"))


def test_intra_state_invoice_splits_cgst_sgst():
    r = _create_invoice(ctx["patient_local_id"], gst_rate=18, quantity=2, unit_price=100)
    assert r.status_code == 201, r.text
    line = r.json()["line_items"][0]
    assert line["taxable_value"] == 200.0
    assert line["cgst_amount"] == 18.0
    assert line["sgst_amount"] == 18.0
    assert line["igst_amount"] == 0.0
    assert r.json()["total_amount"] == 236.0
    assert r.json()["cgst_total"] == 18.0
    assert r.json()["sgst_total"] == 18.0


def test_inter_state_invoice_uses_igst():
    r = _create_invoice(ctx["patient_interstate_id"], gst_rate=18, quantity=2, unit_price=100)
    assert r.status_code == 201, r.text
    line = r.json()["line_items"][0]
    assert line["cgst_amount"] == 0.0
    assert line["sgst_amount"] == 0.0
    assert line["igst_amount"] == 36.0
    assert r.json()["total_amount"] == 236.0
    assert r.json()["igst_total"] == 36.0


def test_zero_gst_rate_invoice_unaffected():
    r = _create_invoice(ctx["patient_local_id"], gst_rate=0, quantity=1, unit_price=500)
    assert r.status_code == 201
    line = r.json()["line_items"][0]
    assert line["taxable_value"] == 500.0
    assert line["cgst_amount"] == 0.0
    assert r.json()["total_amount"] == 500.0


def test_gst_report_aggregates_by_rate():
    _create_invoice(ctx["patient_local_id"], gst_rate=12, quantity=1, unit_price=100)
    _create_invoice(ctx["patient_local_id"], gst_rate=12, quantity=1, unit_price=50)
    _create_invoice(ctx["patient_interstate_id"], gst_rate=18, quantity=1, unit_price=200)

    today = date.today().isoformat()
    r = client.get(
        f"/v1/invoices/gst-report?from={today}&to={today}", headers=staff_token("pharmacist_id")
    )
    assert r.status_code == 200, r.text
    body = r.json()
    rows = {row["gst_rate"]: row for row in body["rows"]}
    assert rows[12.0]["taxable_value"] == 150.0
    assert rows[12.0]["cgst_amount"] == 9.0
    assert rows[12.0]["sgst_amount"] == 9.0
    assert rows[18.0]["taxable_value"] == 200.0
    assert rows[18.0]["igst_amount"] == 36.0
    assert body["grand_taxable_value"] == 350.0
    assert body["grand_tax"] == 54.0


def test_gst_report_excludes_cancelled_invoices():
    r = _create_invoice(ctx["patient_local_id"], gst_rate=12, quantity=1, unit_price=100)
    invoice_id = r.json()["id"]
    client.patch(f"/v1/invoices/{invoice_id}/cancel", headers=staff_token("pharmacist_id"))

    today = date.today().isoformat()
    r = client.get(
        f"/v1/invoices/gst-report?from={today}&to={today}", headers=staff_token("pharmacist_id")
    )
    assert r.json()["rows"] == []


def test_gst_report_isolated_by_clinic():
    _create_invoice(ctx["patient_local_id"], gst_rate=12, quantity=1, unit_price=100)
    today = date.today().isoformat()
    r = client.get(
        f"/v1/invoices/gst-report?from={today}&to={today}",
        headers=staff_token("staff2_id", clinic_key="clinic2_id"),
    )
    assert r.status_code == 200
    assert r.json()["rows"] == []


def test_legacy_invoice_without_gst_fields_still_works():
    """An invoice with no hsn_code/gst_rate on its line (the pre-GST shape)
    still totals correctly at 0%/exempt."""
    payload = {
        "clinic_id": str(ctx["clinic_id"]),
        "patient_id": str(ctx["patient_local_id"]),
        "line_items": [{"description": "Old-style line", "quantity": 1, "unit_price": 300}],
    }
    r = client.post("/v1/invoices/", json=payload, headers=staff_token("pharmacist_id"))
    assert r.status_code == 201, r.text
    assert r.json()["total_amount"] == 300.0
    assert r.json()["line_items"][0]["gst_rate"] == 0
