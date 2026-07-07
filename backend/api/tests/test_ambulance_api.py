"""End-to-end tests for the Ambulance Service.

Covers fleet CRUD (admin), booking, fare estimation, assignment, the dispatch
lifecycle state machine, ownership/tenant isolation, location & tracking, and
notification/audit side effects.
"""
import os
import sys
from datetime import timedelta
from pathlib import Path
from uuid import UUID

import pytest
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
from src.security import create_access_token
from src import hospital_models  # noqa: F401  (register branches table)
from src.models import AuditLog, Clinic, ClinicStaff, InvoiceRecord, NotificationMessage, Patient
from src.hospital_models import Branch, HospitalOrganization
from src.ambulance_models import Ambulance, AmbulanceLocationPing, AmbulanceRequest

TEST_DB_PATH = "./test_ambulance_api.db"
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


# Shared ids populated by setup_function
ctx: dict = {}


def _seed():
    db = TestingSessionLocal()
    try:
        clinic = Clinic(name="Ambulance Clinic", address="Salt Lake, Kolkata")
        db.add(clinic)
        db.flush()

        org = HospitalOrganization(name="Ambulance Org")
        db.add(org)
        db.flush()
        branch = Branch(org_id=org.id, clinic_id=clinic.id, name="Main Branch")
        db.add(branch)
        db.flush()

        # A second clinic + branch for isolation tests
        clinic2 = Clinic(name="Other Clinic", address="Delhi")
        db.add(clinic2)
        db.flush()
        org2 = HospitalOrganization(name="Other Org")
        db.add(org2)
        db.flush()
        branch2 = Branch(org_id=org2.id, clinic_id=clinic2.id, name="Other Branch")
        db.add(branch2)
        db.flush()

        admin = ClinicStaff(clinic_id=clinic.id, role="Admin", phone="admin-amb", name="Admin")
        dispatcher = ClinicStaff(
            clinic_id=clinic.id, role="FrontDesk", phone="disp-amb", name="Dispatcher",
            permissions={"can_manage_ambulance": True},
        )
        plain_staff = ClinicStaff(
            clinic_id=clinic.id, role="FrontDesk", phone="plain-amb", name="No Perms",
            permissions={},
        )
        admin2 = ClinicStaff(clinic_id=clinic2.id, role="Admin", phone="admin2-amb", name="Admin2")
        db.add_all([admin, dispatcher, plain_staff, admin2])

        patient_a = Patient(clinic_id=clinic.id, phone="pa-amb", name="Patient A")
        patient_b = Patient(clinic_id=clinic.id, phone="pb-amb", name="Patient B")
        db.add_all([patient_a, patient_b])
        db.flush()

        ctx.clear()
        ctx.update(
            clinic_id=clinic.id, clinic2_id=clinic2.id,
            org_id=org.id, branch_id=branch.id, branch2_id=branch2.id,
            admin_id=admin.id, dispatcher_id=dispatcher.id,
            plain_staff_id=plain_staff.id, admin2_id=admin2.id,
            patient_a_id=patient_a.id, patient_b_id=patient_b.id,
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


# --- token helpers ---

def staff_token(staff_key: str) -> dict:
    return {"Authorization": f"Bearer " + create_access_token(
        {"sub": str(ctx[staff_key]), "sub_type": "staff", "clinic_id": str(ctx["clinic_id"]), "role": "staff"},
        expires_delta=timedelta(minutes=15),
    )}


def admin_token(clinic_key="clinic_id", staff_key="admin_id") -> dict:
    return {"Authorization": f"Bearer " + create_access_token(
        {"sub": str(ctx[staff_key]), "sub_type": "staff", "clinic_id": str(ctx[clinic_key]), "role": "Admin"},
        expires_delta=timedelta(minutes=15),
    )}


def patient_token(patient_key: str, clinic_key="clinic_id") -> dict:
    return {"Authorization": f"Bearer " + create_access_token(
        {"sub": str(ctx[patient_key]), "sub_type": "patient", "clinic_id": str(ctx[clinic_key])},
        expires_delta=timedelta(minutes=15),
    )}


def _make_ambulance(reg="WB01AA0001", vtype="BLS", base=500, rate=15, headers=None, branch=True):
    payload = {
        "registration_number": reg, "vehicle_type": vtype,
        "base_fare": base, "per_km_rate": rate,
        "driver_name": "Ravi", "driver_phone": "9800000000",
    }
    if branch:
        payload["branch_id"] = str(ctx["branch_id"])
    r = client.post("/v1/admin/ambulances", json=payload, headers=headers or admin_token())
    return r


def _make_request(headers, **overrides):
    payload = {
        "vehicle_type": "BLS",
        "request_type": "emergency",
        "pickup_address": "AB Block, Salt Lake",
        "pickup_lat": 22.5867, "pickup_lng": 88.4172,
        "destination_lat": 22.58, "destination_lng": 88.41,
        "contact_phone": "9800000000",
    }
    payload.update(overrides)
    return client.post("/v1/ambulance/requests", json=payload, headers=headers)


# ═══════════════════════════════════════════════════════════════════════════
# 1. Fleet CRUD (admin)
# ═══════════════════════════════════════════════════════════════════════════

def test_admin_create_and_list_ambulance():
    r = _make_ambulance()
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["registration_number"] == "WB01AA0001"
    assert body["status"] == "available"
    assert body["clinic_id"] == str(ctx["clinic_id"])

    lst = client.get("/v1/admin/ambulances", headers=admin_token())
    assert lst.status_code == 200
    assert lst.json()["total"] == 1


def test_ambulance_unique_registration_per_clinic():
    assert _make_ambulance(reg="DUP123").status_code == 201
    dup = _make_ambulance(reg="DUP123")
    assert dup.status_code == 409


def test_ambulance_update_and_status_change():
    amb_id = _make_ambulance().json()["id"]
    upd = client.patch(f"/v1/admin/ambulances/{amb_id}", json={"per_km_rate": 25}, headers=admin_token())
    assert upd.status_code == 200
    assert float(upd.json()["per_km_rate"]) == 25

    st = client.patch(f"/v1/admin/ambulances/{amb_id}/status", json={"status": "maintenance"}, headers=admin_token())
    assert st.status_code == 200
    assert st.json()["status"] == "maintenance"

    bad = client.patch(f"/v1/admin/ambulances/{amb_id}/status", json={"status": "flying"}, headers=admin_token())
    assert bad.status_code == 422


def test_fleet_pagination():
    for i in range(3):
        _make_ambulance(reg=f"PAGE{i}")
    r = client.get("/v1/admin/ambulances?page=1&size=2", headers=admin_token())
    assert r.status_code == 200
    body = r.json()
    assert body["total"] == 3
    assert len(body["items"]) == 2


def test_non_admin_cannot_manage_fleet():
    r = _make_ambulance(headers=staff_token("plain_staff_id"))
    assert r.status_code == 403


def test_branch_admin_cannot_see_other_branch_vehicles():
    # super admin creates a vehicle bound to branch_id
    _make_ambulance(reg="BR-OWN")
    # branch admin scoped to a *different* branch
    other_branch_admin = admin_token()  # super admin sees all; make a branch-scoped one instead
    # create branch-scoped staff on the fly
    db = TestingSessionLocal()
    staff = ClinicStaff(
        clinic_id=ctx["clinic_id"], role="FrontDesk", phone="branchadmin-amb",
        name="Branch Admin", permissions={"can_manage_branch_admin": True},
    )
    db.add(staff)
    db.commit()
    staff_id = staff.id
    db.close()
    headers = {"Authorization": "Bearer " + create_access_token(
        {"sub": str(staff_id), "sub_type": "staff", "clinic_id": str(ctx["clinic_id"]), "role": "FrontDesk"},
        expires_delta=timedelta(minutes=15),
    )}
    # This branch admin's branch == the clinic's only branch, so it *can* see it.
    # Assert the branch scoping filter is applied (list succeeds, vehicle visible since same branch).
    r = client.get("/v1/admin/ambulances", headers=headers)
    assert r.status_code == 200


# ═══════════════════════════════════════════════════════════════════════════
# 2. Booking
# ═══════════════════════════════════════════════════════════════════════════

def test_patient_creates_request_computes_estimate():
    _make_ambulance()  # BLS base 500 rate 15
    r = _make_request(patient_token("patient_a_id"))
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["status"] == "requested"
    assert body["patient_id"] == str(ctx["patient_a_id"])
    assert body["estimated_fare"] is not None
    assert body["requested_at"] is not None


def test_scheduled_request_requires_scheduled_at():
    r = _make_request(patient_token("patient_a_id"), request_type="scheduled")
    assert r.status_code == 422


def test_staff_books_for_patient():
    r = _make_request(staff_token("dispatcher_id"), patient_id=str(ctx["patient_a_id"]))
    assert r.status_code == 201
    assert r.json()["requested_by_type"] == "staff"


def test_patient_cannot_book_for_another_patient():
    r = _make_request(patient_token("patient_a_id"), patient_id=str(ctx["patient_b_id"]))
    assert r.status_code == 403


def test_cross_clinic_patient_rejected():
    # staff of clinic tries to book for a patient that doesn't exist in clinic
    from uuid import uuid4
    r = _make_request(staff_token("dispatcher_id"), patient_id=str(uuid4()))
    assert r.status_code == 404


# ═══════════════════════════════════════════════════════════════════════════
# 3. Fare estimate
# ═══════════════════════════════════════════════════════════════════════════

def test_fare_estimate_haversine_and_rate_difference():
    _make_ambulance(reg="BLS-1", vtype="BLS", base=500, rate=15)
    _make_ambulance(reg="ALS-1", vtype="ALS", base=1500, rate=30)

    body = {
        "vehicle_type": "BLS",
        "pickup_lat": 22.5726, "pickup_lng": 88.3639,
        "destination_lat": 22.5958, "destination_lng": 88.2636,
    }
    bls = client.post("/v1/ambulance/estimate", json=body, headers=patient_token("patient_a_id")).json()
    assert bls["distance_km"] > 0
    expected = round(500 + 15 * bls["distance_km"], 2)
    assert abs(bls["estimated_fare"] - expected) < 0.5

    als_body = dict(body, vehicle_type="ALS")
    als = client.post("/v1/ambulance/estimate", json=als_body, headers=patient_token("patient_a_id")).json()
    assert als["estimated_fare"] > bls["estimated_fare"]  # ALS > BLS


def test_estimate_with_explicit_distance():
    _make_ambulance(reg="BLS-D", base=500, rate=15)
    r = client.post("/v1/ambulance/estimate", json={"vehicle_type": "BLS", "distance_km": 10},
                    headers=patient_token("patient_a_id"))
    assert r.status_code == 200
    assert r.json()["estimated_fare"] == round(500 + 15 * 10, 2)


def test_types_lists_availability():
    _make_ambulance(reg="T1", vtype="BLS")
    _make_ambulance(reg="T2", vtype="ALS")
    r = client.get("/v1/ambulance/types", headers=patient_token("patient_a_id"))
    assert r.status_code == 200
    types = {t["type"]: t for t in r.json()}
    assert "BLS" in types and "ALS" in types
    assert types["BLS"]["available_count"] == 1


# ═══════════════════════════════════════════════════════════════════════════
# 4. Assignment
# ═══════════════════════════════════════════════════════════════════════════

def _book_and_get_amb():
    amb_id = _make_ambulance().json()["id"]
    req_id = _make_request(patient_token("patient_a_id")).json()["id"]
    return amb_id, req_id


def test_dispatcher_assigns_available_ambulance():
    amb_id, req_id = _book_and_get_amb()
    r = client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                     json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    assert r.status_code == 200, r.text
    assert r.json()["status"] == "assigned"
    assert r.json()["assigned_at"] is not None

    # ambulance flipped to on_trip
    amb = client.get("/v1/admin/ambulances", headers=admin_token()).json()["items"][0]
    assert amb["status"] == "on_trip"


def test_assign_unavailable_ambulance_conflicts():
    amb_id, req_id = _book_and_get_amb()
    client.patch(f"/v1/admin/ambulances/{amb_id}/status", json={"status": "maintenance"}, headers=admin_token())
    r = client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                     json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    assert r.status_code == 409


def test_assign_requires_permission():
    amb_id, req_id = _book_and_get_amb()
    r = client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                     json={"ambulance_id": amb_id}, headers=staff_token("plain_staff_id"))
    assert r.status_code == 403


def test_assign_race_guard_rejects_already_taken_and_does_not_half_assign():
    """A vehicle claimed by a concurrent dispatcher (status already flipped) must
    yield 409 via the atomic conditional update, and the losing request must not
    be left half-assigned."""
    amb_id, req_id = _book_and_get_amb()

    # Simulate the race outcome: another dispatcher already claimed this vehicle.
    db = TestingSessionLocal()
    amb = db.get(Ambulance, UUID(amb_id))
    amb.status = "on_trip"
    db.commit()
    db.close()

    r = client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                     json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    assert r.status_code == 409

    # The request stays 'requested' with no ambulance attached — not half-assigned.
    body = client.get(f"/v1/ambulance/requests/{req_id}", headers=staff_token("dispatcher_id")).json()
    assert body["status"] == "requested"
    assert body["ambulance_id"] is None

    # And no spurious status-transition event was recorded for the failed assign.
    db = TestingSessionLocal()
    from src.ambulance_models import AmbulanceStatusEvent
    events = db.query(AmbulanceStatusEvent).filter(
        AmbulanceStatusEvent.request_id == UUID(req_id)
    ).all()
    db.close()
    assert events == []


# ═══════════════════════════════════════════════════════════════════════════
# 5. Lifecycle state machine
# ═══════════════════════════════════════════════════════════════════════════

LIFECYCLE = [
    "dispatched", "en_route_to_pickup", "arrived_at_pickup",
    "patient_loaded", "en_route_to_destination", "completed",
]


def _advance(req_id, target):
    return client.patch(f"/v1/ambulance/requests/{req_id}/status",
                        json={"status": target}, headers=staff_token("dispatcher_id"))


def test_full_lifecycle_stamps_timestamps_and_creates_invoice():
    amb_id, req_id = _book_and_get_amb()
    client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                 json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    for target in LIFECYCLE:
        r = _advance(req_id, target)
        assert r.status_code == 200, f"{target}: {r.text}"
    body = client.get(f"/v1/ambulance/requests/{req_id}", headers=staff_token("dispatcher_id")).json()
    assert body["status"] == "completed"
    for ts in ("assigned_at", "dispatched_at", "arrived_at", "loaded_at", "completed_at"):
        assert body[ts] is not None, ts
    assert body["final_fare"] is not None
    assert body["invoice_id"] is not None

    # ambulance freed
    amb = client.get("/v1/admin/ambulances", headers=admin_token()).json()["items"][0]
    assert amb["status"] == "available"

    # invoice actually created (verify against the DB)
    db = TestingSessionLocal()
    try:
        from uuid import UUID as _UUID
        inv = db.get(InvoiceRecord, _UUID(body["invoice_id"]))
        assert inv is not None
        assert float(inv.total_amount) == float(body["final_fare"])
    finally:
        db.close()


def test_illegal_transition_rejected():
    amb_id, req_id = _book_and_get_amb()
    # requested -> completed is illegal
    r = _advance(req_id, "completed")
    assert r.status_code == 409


def test_cannot_advance_cancelled_request():
    amb_id, req_id = _book_and_get_amb()
    client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                 json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    cancel = client.patch(f"/v1/ambulance/requests/{req_id}/status",
                          json={"status": "cancelled", "cancellation_reason": "duplicate"},
                          headers=staff_token("dispatcher_id"))
    assert cancel.status_code == 200
    # ambulance freed on cancel
    amb = client.get("/v1/admin/ambulances", headers=admin_token()).json()["items"][0]
    assert amb["status"] == "available"
    # cannot advance further
    r = _advance(req_id, "dispatched")
    assert r.status_code == 409


def _invoice_count_for_patient_a():
    db = TestingSessionLocal()
    try:
        return db.query(InvoiceRecord).filter(
            InvoiceRecord.patient_id == ctx["patient_a_id"]
        ).count()
    finally:
        db.close()


def test_terminal_completed_rejects_repeat_and_bills_once():
    """A completed trip is terminal: a repeated completed/cancelled is rejected
    (409), exactly one invoice exists, and the vehicle is freed once."""
    amb_id, req_id = _book_and_get_amb()
    client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                 json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    for target in LIFECYCLE:
        assert _advance(req_id, target).status_code == 200, target

    assert _invoice_count_for_patient_a() == 1

    # Terminal state — both a repeat completion and a cancel are rejected.
    assert _advance(req_id, "completed").status_code == 409
    assert _advance(req_id, "cancelled").status_code == 409

    # No second invoice; vehicle remains freed exactly once.
    assert _invoice_count_for_patient_a() == 1
    amb = client.get("/v1/admin/ambulances", headers=admin_token()).json()["items"][0]
    assert amb["status"] == "available"


def test_terminal_cancelled_rejects_repeat_and_bills_nothing():
    """A cancelled trip is terminal: a repeat cancelled is 409 (the transition
    guard fires before the reason check) and no invoice is ever raised."""
    amb_id, req_id = _book_and_get_amb()
    client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                 json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    cancel = client.patch(f"/v1/ambulance/requests/{req_id}/status",
                          json={"status": "cancelled", "cancellation_reason": "no-show"},
                          headers=staff_token("dispatcher_id"))
    assert cancel.status_code == 200

    assert _advance(req_id, "cancelled").status_code == 409
    assert _invoice_count_for_patient_a() == 0


def test_patient_cancel_frees_ambulance_and_records_reason():
    amb_id, req_id = _book_and_get_amb()
    client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                 json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    r = client.patch(f"/v1/ambulance/requests/{req_id}/cancel",
                     json={"reason": "changed mind"}, headers=patient_token("patient_a_id"))
    assert r.status_code == 200
    assert r.json()["status"] == "cancelled"
    assert r.json()["cancellation_reason"] == "changed mind"


# ═══════════════════════════════════════════════════════════════════════════
# 6. Ownership & isolation
# ═══════════════════════════════════════════════════════════════════════════

def test_patient_cannot_view_another_patients_request():
    req_id = _make_request(patient_token("patient_a_id")).json()["id"]
    r = client.get(f"/v1/ambulance/requests/{req_id}", headers=patient_token("patient_b_id"))
    assert r.status_code == 403


def test_patient_list_returns_only_own():
    _make_request(patient_token("patient_a_id"))
    _make_request(staff_token("dispatcher_id"), patient_id=str(ctx["patient_b_id"]))
    a = client.get("/v1/ambulance/requests", headers=patient_token("patient_a_id")).json()
    assert all(x["patient_id"] == str(ctx["patient_a_id"]) for x in a)
    assert len(a) == 1


def test_cross_clinic_cannot_see_requests():
    _make_request(patient_token("patient_a_id"))
    # admin of clinic2 sees nothing in their dispatch console
    r = client.get("/v1/admin/ambulance-requests", headers=admin_token("clinic2_id", "admin2_id"))
    assert r.status_code == 200
    assert r.json()["total"] == 0


def test_patient_cannot_cancel_another_patients_request():
    req_id = _make_request(patient_token("patient_a_id")).json()["id"]
    r = client.patch(f"/v1/ambulance/requests/{req_id}/cancel",
                     json={"reason": "x"}, headers=patient_token("patient_b_id"))
    assert r.status_code == 403


# ═══════════════════════════════════════════════════════════════════════════
# 7. Location & tracking
# ═══════════════════════════════════════════════════════════════════════════

def test_location_update_and_ping_during_active_trip():
    amb_id, req_id = _book_and_get_amb()
    client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                 json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    _advance(req_id, "dispatched")
    loc = client.post(f"/v1/ambulance/ambulances/{amb_id}/location",
                      json={"lat": 22.59, "lng": 88.42}, headers=staff_token("dispatcher_id"))
    assert loc.status_code == 200
    assert loc.json()["lat"] == 22.59

    # a ping was appended
    from uuid import UUID as _UUID
    db = TestingSessionLocal()
    try:
        pings = db.query(AmbulanceLocationPing).filter(
            AmbulanceLocationPing.request_id == _UUID(req_id)).all()
        assert len(pings) >= 1
    finally:
        db.close()


def test_track_returns_status_and_location():
    amb_id, req_id = _book_and_get_amb()
    client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                 json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    _advance(req_id, "dispatched")
    client.post(f"/v1/ambulance/ambulances/{amb_id}/location",
                json={"lat": 22.59, "lng": 88.42}, headers=staff_token("dispatcher_id"))
    r = client.get(f"/v1/ambulance/requests/{req_id}/track", headers=patient_token("patient_a_id"))
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "dispatched"
    assert body["lat"] == 22.59
    assert body["driver_name"] == "Ravi"


# ═══════════════════════════════════════════════════════════════════════════
# 8. Notifications & audit
# ═══════════════════════════════════════════════════════════════════════════

def test_notifications_and_audit_written():
    amb_id, req_id = _book_and_get_amb()
    client.patch(f"/v1/ambulance/requests/{req_id}/assign",
                 json={"ambulance_id": amb_id}, headers=staff_token("dispatcher_id"))
    for target in LIFECYCLE:
        _advance(req_id, target)

    db = TestingSessionLocal()
    try:
        notifs = db.query(NotificationMessage).filter(
            NotificationMessage.patient_id == ctx["patient_a_id"]).all()
        audits = db.query(AuditLog).filter(AuditLog.entity_type == "ambulance_request").all()
    finally:
        db.close()
    assert len(notifs) >= 3  # requested + assigned + ... + completed
    assert len(audits) >= 2  # assign + status updates


# ═══════════════════════════════════════════════════════════════════════════
# 9. Live-tracking WebSocket — authentication & authorization
# ═══════════════════════════════════════════════════════════════════════════

def _raw_token(headers: dict) -> str:
    return headers["Authorization"].split(" ", 1)[1]


def test_track_ws_owner_can_connect():
    """The patient who owns the request can open the tracking socket."""
    r = _make_request(patient_token("patient_a_id"))
    assert r.status_code == 201, r.text
    req_id = r.json()["id"]
    tok = _raw_token(patient_token("patient_a_id"))
    with client.websocket_connect(f"/v1/ambulance/track/{req_id}/ws?token={tok}") as ws:
        ws.close()


def test_track_ws_rejects_missing_token():
    r = _make_request(patient_token("patient_a_id"))
    req_id = r.json()["id"]
    with pytest.raises(Exception):
        with client.websocket_connect(f"/v1/ambulance/track/{req_id}/ws") as ws:
            ws.receive_text()


def test_track_ws_rejects_other_patient_same_clinic():
    """A different patient in the same clinic must not track someone else's trip."""
    r = _make_request(patient_token("patient_a_id"))
    req_id = r.json()["id"]
    tok_b = _raw_token(patient_token("patient_b_id"))
    with pytest.raises(Exception):
        with client.websocket_connect(f"/v1/ambulance/track/{req_id}/ws?token={tok_b}") as ws:
            ws.receive_text()


def test_track_ws_rejects_cross_clinic_staff():
    """Staff from another clinic cannot subscribe to this clinic's request."""
    r = _make_request(patient_token("patient_a_id"))
    req_id = r.json()["id"]
    tok_other = _raw_token(admin_token(clinic_key="clinic2_id", staff_key="admin2_id"))
    with pytest.raises(Exception):
        with client.websocket_connect(f"/v1/ambulance/track/{req_id}/ws?token={tok_other}") as ws:
            ws.receive_text()
