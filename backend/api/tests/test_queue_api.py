"""End-to-end tests for the OPD queue / token management feature.

Covers token issuing + sequential numbering (per doctor+day), the lifecycle
state machine (call/status transitions, valid & invalid), my-token position
+ wait estimate, now-serving, clinic/patient isolation, pagination, and the
live-queue WebSocket's auth smoke tests.
"""
import os
import sys
from datetime import date, timedelta
from pathlib import Path

import pytest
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
from src.models import Appointment, Clinic, ClinicStaff, NotificationMessage, Patient, Visit
from src.hospital_models import Branch, HospitalOrganization
from src.queue_models import QueueToken

TEST_DB_PATH = "./test_queue_api.db"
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
        clinic = Clinic(name="Queue Clinic", address="Salt Lake, Kolkata")
        db.add(clinic)
        db.flush()

        org = HospitalOrganization(name="Queue Org")
        db.add(org)
        db.flush()
        branch = Branch(org_id=org.id, clinic_id=clinic.id, name="Main Branch")
        db.add(branch)
        db.flush()

        clinic2 = Clinic(name="Other Clinic", address="Delhi")
        db.add(clinic2)
        db.flush()
        org2 = HospitalOrganization(name="Other Org")
        db.add(org2)
        db.flush()
        branch2 = Branch(org_id=org2.id, clinic_id=clinic2.id, name="Other Branch")
        db.add(branch2)
        db.flush()

        admin = ClinicStaff(
            clinic_id=clinic.id, role="Admin", phone="admin-q", name="Admin",
            permissions={"can_manage_appointments": True},
        )
        frontdesk = ClinicStaff(
            clinic_id=clinic.id, role="FrontDesk", phone="fd-q", name="Front Desk",
            permissions={"can_manage_appointments": True},
        )
        plain_staff = ClinicStaff(
            clinic_id=clinic.id, role="FrontDesk", phone="plain-q", name="No Perms",
            permissions={},
        )
        doctor = ClinicStaff(clinic_id=clinic.id, role="Doctor", phone="doc-q", name="Dr. Roy")
        doctor2 = ClinicStaff(clinic_id=clinic.id, role="Doctor", phone="doc2-q", name="Dr. Sen")
        admin2 = ClinicStaff(clinic_id=clinic2.id, role="Admin", phone="admin2-q", name="Admin2")
        db.add_all([admin, frontdesk, plain_staff, doctor, doctor2, admin2])
        db.flush()

        patient_a = Patient(clinic_id=clinic.id, phone="pa-q", name="Patient A")
        patient_b = Patient(clinic_id=clinic.id, phone="pb-q", name="Patient B")
        db.add_all([patient_a, patient_b])
        db.flush()

        appt = Appointment(
            clinic_id=clinic.id, patient_id=patient_a.id, doctor_id=doctor.id,
            appointment_date=date.today(), appointment_time="10:00", status="confirmed",
        )
        db.add(appt)
        db.flush()

        visit = Visit(
            clinic_id=clinic.id, patient_id=patient_a.id, doctor_id=doctor.id,
            visit_date=date.today(),
        )
        db.add(visit)
        db.flush()

        ctx.clear()
        ctx.update(
            clinic_id=clinic.id, clinic2_id=clinic2.id,
            org_id=org.id, branch_id=branch.id, branch2_id=branch2.id,
            admin_id=admin.id, frontdesk_id=frontdesk.id, plain_staff_id=plain_staff.id,
            doctor_id=doctor.id, doctor2_id=doctor2.id, admin2_id=admin2.id,
            patient_a_id=patient_a.id, patient_b_id=patient_b.id,
            appointment_id=appt.id, visit_id=visit.id,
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

def staff_token(staff_key: str, clinic_key: str = "clinic_id") -> dict:
    return {"Authorization": "Bearer " + create_access_token(
        {"sub": str(ctx[staff_key]), "sub_type": "staff", "clinic_id": str(ctx[clinic_key]), "role": "staff"},
        expires_delta=timedelta(minutes=15),
    )}


def admin_token(clinic_key="clinic_id", staff_key="admin_id") -> dict:
    return {"Authorization": "Bearer " + create_access_token(
        {"sub": str(ctx[staff_key]), "sub_type": "staff", "clinic_id": str(ctx[clinic_key]), "role": "Admin"},
        expires_delta=timedelta(minutes=15),
    )}


def patient_token(patient_key: str, clinic_key="clinic_id") -> dict:
    return {"Authorization": "Bearer " + create_access_token(
        {"sub": str(ctx[patient_key]), "sub_type": "patient", "clinic_id": str(ctx[clinic_key])},
        expires_delta=timedelta(minutes=15),
    )}


def _raw_token(headers: dict) -> str:
    return headers["Authorization"].split(" ", 1)[1]


def _issue(headers=None, **overrides):
    payload = {"doctor_id": str(ctx["doctor_id"]), "patient_name": "Walk-in Wanda"}
    payload.update(overrides)
    return client.post("/v1/queue/tokens", json=payload, headers=headers or admin_token())


# ═══════════════════════════════════════════════════════════════════════════
# 1. Issuing + sequential numbering
# ═══════════════════════════════════════════════════════════════════════════

def test_issue_token_walkin():
    r = _issue()
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["token_number"] == 1
    assert body["status"] == "waiting"
    assert body["doctor_id"] == str(ctx["doctor_id"])
    assert body["patient_name"] == "Walk-in Wanda"


def test_numbering_sequential_per_doctor_and_day():
    n1 = _issue().json()["token_number"]
    n2 = _issue().json()["token_number"]
    n3 = _issue().json()["token_number"]
    assert [n1, n2, n3] == [1, 2, 3]

    # A different doctor's queue starts its own count at 1.
    other = _issue(doctor_id=str(ctx["doctor2_id"])).json()
    assert other["token_number"] == 1


def test_numbering_resets_next_day():
    _issue()
    tomorrow = (date.today() + timedelta(days=1)).isoformat()
    r = _issue(service_date=tomorrow)
    assert r.status_code == 201
    assert r.json()["token_number"] == 1


def test_issue_from_appointment_defaults_doctor_and_patient():
    r = _issue(doctor_id=None, patient_name=None, appointment_id=str(ctx["appointment_id"]))
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["doctor_id"] == str(ctx["doctor_id"])
    assert body["patient_id"] == str(ctx["patient_a_id"])
    assert body["appointment_id"] == str(ctx["appointment_id"])


def test_issue_walkin_requires_patient_or_name():
    r = _issue(patient_name=None)
    assert r.status_code == 400


def test_issue_requires_permission():
    r = _issue(headers=staff_token("plain_staff_id"))
    assert r.status_code == 403


def test_issue_rejects_unknown_doctor():
    r = _issue(doctor_id=str(ctx["admin_id"]))  # not a Doctor role
    assert r.status_code == 404


# ═══════════════════════════════════════════════════════════════════════════
# 2. Lifecycle transitions
# ═══════════════════════════════════════════════════════════════════════════

def test_call_then_serve_then_complete():
    tok_id = _issue().json()["id"]

    r = client.patch(f"/v1/queue/tokens/{tok_id}/call", headers=admin_token())
    assert r.status_code == 200, r.text
    assert r.json()["status"] == "called"
    assert r.json()["called_at"] is not None

    r = client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "in_service"}, headers=admin_token())
    assert r.status_code == 200
    assert r.json()["status"] == "in_service"
    assert r.json()["served_at"] is not None

    r = client.patch(
        f"/v1/queue/tokens/{tok_id}/status",
        json={"status": "completed", "visit_id": str(ctx["visit_id"])},
        headers=admin_token(),
    )
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "completed"
    assert body["completed_at"] is not None
    assert body["visit_id"] == str(ctx["visit_id"])


def test_cannot_call_a_token_twice():
    tok_id = _issue().json()["id"]
    client.patch(f"/v1/queue/tokens/{tok_id}/call", headers=admin_token())
    r = client.patch(f"/v1/queue/tokens/{tok_id}/call", headers=admin_token())
    assert r.status_code == 400


def test_illegal_transition_rejected():
    tok_id = _issue().json()["id"]
    # waiting -> completed is not a legal direct transition.
    r = client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "completed"}, headers=admin_token())
    assert r.status_code == 400

    # completed is terminal.
    client.patch(f"/v1/queue/tokens/{tok_id}/call", headers=admin_token())
    client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "in_service"}, headers=admin_token())
    client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "completed"}, headers=admin_token())
    r = client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "waiting"}, headers=admin_token())
    assert r.status_code == 400


def test_skip_and_requeue():
    tok_id = _issue().json()["id"]
    r = client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "skipped"}, headers=admin_token())
    assert r.status_code == 200
    assert r.json()["status"] == "skipped"

    r = client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "waiting"}, headers=admin_token())
    assert r.status_code == 200
    assert r.json()["status"] == "waiting"


def test_status_update_requires_permission():
    tok_id = _issue().json()["id"]
    r = client.patch(
        f"/v1/queue/tokens/{tok_id}/status", json={"status": "skipped"}, headers=staff_token("plain_staff_id")
    )
    assert r.status_code == 403


def test_complete_with_unknown_visit_rejected():
    tok_id = _issue().json()["id"]
    client.patch(f"/v1/queue/tokens/{tok_id}/call", headers=admin_token())
    client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "in_service"}, headers=admin_token())
    r = client.patch(
        f"/v1/queue/tokens/{tok_id}/status",
        json={"status": "completed", "visit_id": "00000000-0000-0000-0000-000000000000"},
        headers=admin_token(),
    )
    assert r.status_code == 404


# ═══════════════════════════════════════════════════════════════════════════
# 3. My-token position + wait estimate
# ═══════════════════════════════════════════════════════════════════════════

def test_my_token_position_and_wait():
    r = _issue(patient_id=str(ctx["patient_a_id"]), patient_name=None)
    assert r.status_code == 201
    _issue(patient_name="Second")
    _issue(patient_name="Third")

    r = client.get("/v1/queue/tokens/me", headers=patient_token("patient_a_id"))
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["position"] == 0
    assert body["estimated_wait_minutes"] == 0

    # Two more ahead now shouldn't move patient A (already first), but a
    # token issued *before* A should push A back.
    r = client.get("/v1/queue/tokens/me", headers=patient_token("patient_a_id"))
    assert r.json()["position"] == 0


def test_my_token_position_accounts_for_those_ahead():
    _issue(patient_name="Ahead One")
    _issue(patient_name="Ahead Two")
    r = _issue(patient_id=str(ctx["patient_a_id"]), patient_name=None)
    tok_id = r.json()["id"]

    r = client.get("/v1/queue/tokens/me", headers=patient_token("patient_a_id"))
    body = r.json()
    assert body["id"] == tok_id
    assert body["position"] == 2
    assert body["estimated_wait_minutes"] == 20


def test_my_token_urgent_priority_jumps_queue():
    _issue(patient_name="Ahead One")
    r = _issue(patient_id=str(ctx["patient_a_id"]), patient_name=None, priority="urgent")
    tok_id = r.json()["id"]

    r = client.get("/v1/queue/tokens/me", headers=patient_token("patient_a_id"))
    assert r.json()["id"] == tok_id
    assert r.json()["position"] == 0


def test_my_token_zero_wait_once_called():
    r = _issue(patient_id=str(ctx["patient_a_id"]), patient_name=None)
    tok_id = r.json()["id"]
    client.patch(f"/v1/queue/tokens/{tok_id}/call", headers=admin_token())

    r = client.get("/v1/queue/tokens/me", headers=patient_token("patient_a_id"))
    assert r.json()["position"] == 0

    client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "in_service"}, headers=admin_token())
    client.patch(f"/v1/queue/tokens/{tok_id}/status", json={"status": "completed"}, headers=admin_token())
    r = client.get("/v1/queue/tokens/me", headers=patient_token("patient_a_id"))
    assert r.json()["estimated_wait_minutes"] is None


def test_my_token_404_when_none_today():
    r = client.get("/v1/queue/tokens/me", headers=patient_token("patient_a_id"))
    assert r.status_code == 404


def test_my_token_forbidden_for_staff():
    r = client.get("/v1/queue/tokens/me", headers=admin_token())
    assert r.status_code == 403


# ═══════════════════════════════════════════════════════════════════════════
# 4. Now-serving
# ═══════════════════════════════════════════════════════════════════════════

def test_now_serving_current_and_next_up():
    t1 = _issue(patient_name="First").json()["id"]
    _issue(patient_name="Second")
    _issue(patient_name="Third")
    client.patch(f"/v1/queue/tokens/{t1}/call", headers=admin_token())

    r = client.get(f"/v1/queue/now-serving?doctor_id={ctx['doctor_id']}", headers=admin_token())
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["current"]["id"] == t1
    assert body["current"]["status"] == "called"
    assert len(body["next_up"]) == 2
    assert [t["token_number"] for t in body["next_up"]] == [2, 3]


def test_now_serving_empty_queue():
    r = client.get(f"/v1/queue/now-serving?doctor_id={ctx['doctor_id']}", headers=admin_token())
    assert r.status_code == 200
    body = r.json()
    assert body["current"] is None
    assert body["next_up"] == []


# ═══════════════════════════════════════════════════════════════════════════
# 5. Listing, isolation, pagination
# ═══════════════════════════════════════════════════════════════════════════

def test_list_tokens_clinic_isolated():
    _issue()
    r = client.get("/v1/queue/tokens", headers=admin_token(clinic_key="clinic2_id", staff_key="admin2_id"))
    assert r.status_code == 200
    assert r.json() == []


def test_patient_cannot_see_others_tokens():
    _issue(patient_id=str(ctx["patient_a_id"]), patient_name=None)
    _issue(patient_id=str(ctx["patient_b_id"]), patient_name=None)

    r = client.get("/v1/queue/tokens", headers=patient_token("patient_a_id"))
    assert r.status_code == 200
    body = r.json()
    assert len(body) == 1
    assert body[0]["patient_id"] == str(ctx["patient_a_id"])


def test_get_token_patient_ownership_enforced():
    tok_id = _issue(patient_id=str(ctx["patient_a_id"]), patient_name=None).json()["id"]
    r = client.get(f"/v1/queue/tokens/{tok_id}", headers=patient_token("patient_b_id"))
    assert r.status_code == 403


def test_list_tokens_pagination_capped():
    for i in range(5):
        _issue(patient_name=f"Patient {i}")
    r = client.get("/v1/queue/tokens?limit=2", headers=admin_token())
    assert r.status_code == 200
    assert len(r.json()) == 2

    r = client.get("/v1/queue/tokens?limit=500", headers=admin_token())
    assert r.status_code == 422  # over the le=100 cap


# ═══════════════════════════════════════════════════════════════════════════
# 6. Notification tie-in on call
# ═══════════════════════════════════════════════════════════════════════════

def test_call_notifies_patient():
    tok_id = _issue(patient_id=str(ctx["patient_a_id"]), patient_name=None).json()["id"]
    client.patch(f"/v1/queue/tokens/{tok_id}/call", headers=admin_token())

    db = TestingSessionLocal()
    try:
        notifs = db.query(NotificationMessage).filter(
            NotificationMessage.patient_id == ctx["patient_a_id"]).all()
    finally:
        db.close()
    assert len(notifs) == 1
    assert "your turn" in notifs[0].title.lower()


# ═══════════════════════════════════════════════════════════════════════════
# 7. Live queue WebSocket — authentication
# ═══════════════════════════════════════════════════════════════════════════

def test_queue_ws_staff_can_connect():
    tok = _raw_token(admin_token())
    with client.websocket_connect(f"/v1/queue/ws?doctor_id={ctx['doctor_id']}&token={tok}") as ws:
        ws.close()


def test_queue_ws_patient_can_connect():
    tok = _raw_token(patient_token("patient_a_id"))
    with client.websocket_connect(f"/v1/queue/ws?doctor_id={ctx['doctor_id']}&token={tok}") as ws:
        ws.close()


def test_queue_ws_rejects_missing_token():
    with pytest.raises(Exception):
        with client.websocket_connect(f"/v1/queue/ws?doctor_id={ctx['doctor_id']}") as ws:
            ws.receive_text()


def test_queue_ws_receives_broadcast_on_issue():
    """Same clinic + doctor: issuing a token broadcasts to the live room."""
    tok = _raw_token(admin_token())
    with client.websocket_connect(f"/v1/queue/ws?doctor_id={ctx['doctor_id']}&token={tok}") as ws:
        r = _issue()
        assert r.status_code == 201
        msg = ws.receive_json()
        assert msg["type"] == "issued"
        assert msg["token_number"] == r.json()["token_number"]
        ws.close()
