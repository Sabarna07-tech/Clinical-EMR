"""Model, schema, and WebSocket tests for the Ambulance Service.

Verifies:
1. All ambulance tables register on Base.metadata and create_all succeeds.
2. Column defaults / constraints behave as declared.
3. Pydantic schemas validate required fields and enum-like values.
4. StaffPermissions carries can_manage_ambulance.
5. The live-tracking WebSocket relay authenticates and broadcasts.
"""
import sys
from datetime import timedelta
from pathlib import Path
from uuid import uuid4

import pytest
from sqlalchemy import create_engine, inspect
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import sessionmaker

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.database import Base
import src.models  # noqa: F401
import src.hospital_models  # noqa: F401
from src.ambulance_models import (
    AMBULANCE_REQUEST_STATUSES,
    AMBULANCE_VEHICLE_TYPES,
    Ambulance,
    AmbulanceLocationPing,
    AmbulanceRequest,
    AmbulanceStatusEvent,
)
from src.ambulance_schemas import (
    AmbulanceCreate,
    AmbulanceRequestCreate,
    FareEstimateResponse,
)
from src.schemas import StaffPermissions
from src.models import Clinic


AMBULANCE_TABLES = {
    "ambulances",
    "ambulance_requests",
    "ambulance_location_pings",
    "ambulance_status_events",
}


def test_all_ambulance_tables_registered():
    assert AMBULANCE_TABLES.issubset(set(Base.metadata.tables.keys()))


def test_create_all_succeeds_in_memory():
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    inspector = inspect(engine)
    tables = set(inspector.get_table_names())
    assert AMBULANCE_TABLES.issubset(tables)
    engine.dispose()


def test_ambulance_defaults_and_unique_constraint():
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    Session = sessionmaker(bind=engine)
    db = Session()
    try:
        clinic = Clinic(name="C")
        db.add(clinic)
        db.flush()

        amb = Ambulance(clinic_id=clinic.id, registration_number="REG1")
        db.add(amb)
        db.commit()
        db.refresh(amb)
        # declared defaults
        assert amb.status == "available"
        assert amb.vehicle_type == "BLS"
        assert amb.capacity == 1
        assert amb.is_active is True
        assert float(amb.base_fare) == 0
        assert amb.equipment == {}

        # unique (clinic_id, registration_number)
        dup = Ambulance(clinic_id=clinic.id, registration_number="REG1")
        db.add(dup)
        with pytest.raises(IntegrityError):
            db.commit()
        db.rollback()
    finally:
        db.close()
        engine.dispose()


def test_request_defaults_and_relationships():
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    Session = sessionmaker(bind=engine)
    db = Session()
    try:
        clinic = Clinic(name="C")
        db.add(clinic)
        db.flush()
        req = AmbulanceRequest(
            clinic_id=clinic.id,
            requested_by_type="patient",
            requested_by_id=uuid4(),
            pickup_address="X",
            contact_phone="9",
        )
        db.add(req)
        db.commit()
        db.refresh(req)
        assert req.status == "requested"
        assert req.request_type == "emergency"
        assert req.priority == "normal"
        assert req.requested_at is not None

        ping = AmbulanceLocationPing(request_id=req.id, ambulance_id=uuid4(), lat=1.0, lng=2.0)
        event = AmbulanceStatusEvent(request_id=req.id, from_status="requested", to_status="assigned")
        db.add_all([ping, event])
        db.commit()
        db.refresh(req)
        assert len(req.location_pings) == 1
        assert len(req.status_events) == 1
    finally:
        db.close()
        engine.dispose()


def test_vehicle_types_and_statuses_constants():
    assert "BLS" in AMBULANCE_VEHICLE_TYPES
    assert "ALS" in AMBULANCE_VEHICLE_TYPES
    assert "completed" in AMBULANCE_REQUEST_STATUSES
    assert "cancelled" in AMBULANCE_REQUEST_STATUSES


# --- schema validation ---

def test_staff_permissions_includes_ambulance():
    perms = StaffPermissions(can_manage_ambulance=True)
    assert perms.to_map()["can_manage_ambulance"] is True
    # default is False
    assert StaffPermissions().to_map()["can_manage_ambulance"] is False


def test_ambulance_request_create_requires_pickup_and_contact():
    with pytest.raises(Exception):
        AmbulanceRequestCreate(vehicle_type="BLS")  # missing pickup_address + contact_phone

    ok = AmbulanceRequestCreate(pickup_address="X", contact_phone="9")
    assert ok.vehicle_type == "BLS"
    assert ok.request_type == "emergency"


def test_ambulance_create_defaults():
    payload = AmbulanceCreate(registration_number="R1")
    assert payload.vehicle_type == "BLS"
    assert payload.capacity == 1
    assert payload.base_fare == 0


def test_fare_estimate_response_shape():
    resp = FareEstimateResponse(
        vehicle_type="ALS", base_fare=1500, per_km_rate=30, distance_km=10, estimated_fare=1800
    )
    assert resp.estimated_fare == 1800


# --- WebSocket live-tracking relay ---

def _build_ws_env():
    """Spin up an isolated app+DB for the WS auth test."""
    import os
    from fastapi.testclient import TestClient
    from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
    from sqlalchemy.pool import NullPool
    from src.database import get_db
    from src.main import app
    from src.security import create_access_token
    from src.models import ClinicStaff, Patient

    db_path = "./test_ambulance_ws.db"
    sync = create_engine(f"sqlite:///{db_path}", connect_args={"check_same_thread": False})
    Base.metadata.drop_all(bind=sync)
    Base.metadata.create_all(bind=sync)
    aengine = create_async_engine(f"sqlite+aiosqlite:///{db_path}", poolclass=NullPool)
    ASession = async_sessionmaker(bind=aengine, expire_on_commit=False)

    async def _override():
        async with ASession() as db:
            yield db

    app.dependency_overrides[get_db] = _override

    s = sessionmaker(bind=sync)()
    clinic = Clinic(name="WS Clinic")
    s.add(clinic)
    s.flush()
    patient = Patient(clinic_id=clinic.id, phone="ws-p", name="WS Patient")
    s.add(patient)
    s.flush()
    # A real request the patient owns — the hardened WS authorizes against it
    # (clinic isolation + patient ownership), so tracking needs a persisted row.
    req = AmbulanceRequest(
        clinic_id=clinic.id,
        patient_id=patient.id,
        requested_by_type="patient",
        requested_by_id=patient.id,
        pickup_address="WS pickup",
        contact_phone="ws-phone",
    )
    s.add(req)
    s.commit()
    req_id = str(req.id)
    token = create_access_token(
        {"sub": str(patient.id), "sub_type": "patient", "clinic_id": str(clinic.id)},
        expires_delta=timedelta(minutes=15),
    )
    s.close()

    def cleanup():
        app.dependency_overrides.clear()
        sync.dispose()
        aengine.sync_engine.dispose()
        if os.path.exists(db_path):
            os.remove(db_path)

    return TestClient(app), token, req_id, cleanup


def test_ws_track_rejects_missing_token():
    client, token, req_id, cleanup = _build_ws_env()
    try:
        with pytest.raises(Exception):
            with client.websocket_connect(f"/v1/ambulance/track/{req_id}/ws"):
                pass
    finally:
        cleanup()


def test_ws_track_authenticates_and_relays():
    """Owner connects to their real request and receives server-side broadcasts.

    The channel is receive-only: clients never push messages into the room
    (location updates are broadcast from the server via ``tracking_hub``), so
    this drives the retained relay path rather than the removed client-echo.
    """
    from src.routers.ambulance import tracking_hub

    client, token, req_id, cleanup = _build_ws_env()
    try:
        with client.websocket_connect(f"/v1/ambulance/track/{req_id}/ws?token={token}") as ws:
            # Emit a server-side broadcast on the app's event loop, exactly as
            # the location-update endpoint does, and confirm the socket relays it.
            ws.portal.call(
                tracking_hub.broadcast,
                req_id,
                {"type": "location", "lat": 22.5, "lng": 88.4, "status": "en_route_to_pickup"},
            )
            msg = ws.receive_json()
            assert msg["type"] == "location"
            assert msg["lat"] == 22.5
            assert msg["status"] == "en_route_to_pickup"
    finally:
        cleanup()
