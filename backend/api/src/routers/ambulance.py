"""Ambulance service router — booking, dispatch lifecycle, tracking.

Lifecycle (CAD-style state machine):
    requested → assigned → dispatched → en_route_to_pickup → arrived_at_pickup
    → patient_loaded → en_route_to_destination → completed
    plus terminal `cancelled` from any pre-completion state.
"""
from __future__ import annotations

import math
from collections import defaultdict
from datetime import datetime, timezone
from uuid import UUID

from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    Query,
    WebSocket,
    WebSocketDisconnect,
    status,
)
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from ..ambulance_models import (
    AMBULANCE_REQUEST_STATUSES,
    AMBULANCE_VEHICLE_TYPES,
    Ambulance,
    AmbulanceLocationPing,
    AmbulanceRequest,
    AmbulanceStatusEvent,
)
from ..ambulance_schemas import (
    AmbulanceAssignRequest,
    AmbulanceCancelRequest,
    AmbulanceLocationUpdate,
    AmbulanceRequestCreate,
    AmbulanceRequestResponse,
    AmbulanceRequestStatusUpdate,
    FareEstimateRequest,
    FareEstimateResponse,
    TrackingResponse,
    VehicleTypeInfo,
)
from ..audit import log_audit
from ..database import get_db
from ..models import ClinicStaff, InvoiceLineItem, InvoiceRecord, NotificationMessage, Patient
from ..security import as_uuid, decode_access_token, get_current_user_token

router = APIRouter()

VEHICLE_TYPE_LABELS = {
    "BLS": "Basic Life Support",
    "ALS": "Advanced Life Support (Cardiac)",
    "ICU": "ICU / Critical Care",
    "PTV": "Patient Transport Vehicle",
    "NEONATAL": "Neonatal Ambulance",
    "MORTUARY": "Mortuary Van",
}

# Valid forward transitions of the dispatch state machine.
VALID_TRANSITIONS: dict[str, set[str]] = {
    "requested": {"assigned", "cancelled"},
    "assigned": {"dispatched", "cancelled"},
    "dispatched": {"en_route_to_pickup", "cancelled"},
    "en_route_to_pickup": {"arrived_at_pickup", "cancelled"},
    "arrived_at_pickup": {"patient_loaded", "cancelled"},
    "patient_loaded": {"en_route_to_destination", "cancelled"},
    "en_route_to_destination": {"completed", "cancelled"},
    "completed": set(),
    "cancelled": set(),
}

# status → timestamp column stamped on entry
STATUS_TIMESTAMPS = {
    "assigned": "assigned_at",
    "dispatched": "dispatched_at",
    "arrived_at_pickup": "arrived_at",
    "patient_loaded": "loaded_at",
    "completed": "completed_at",
    "cancelled": "cancelled_at",
}

# Patient may cancel while the trip hasn't loaded the patient yet.
PATIENT_CANCELLABLE_STATUSES = {
    "requested", "assigned", "dispatched", "en_route_to_pickup", "arrived_at_pickup",
}


def _get_context(token: dict) -> tuple[str, str, UUID]:
    """Returns (user_type, user_id, clinic_id) from token.

    ``clinic_id`` is returned as a ``UUID`` so it can be compared directly
    against UUID columns (SQLite's UUID bind processor rejects raw strings).
    """
    return (
        token.get("sub_type"),
        str(token.get("sub")),
        as_uuid(token.get("clinic_id")),
    )


def _now() -> datetime:
    return datetime.now(timezone.utc)


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """Great-circle distance in kilometres."""
    r = 6371.0
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlmb = math.radians(lng2 - lng1)
    a = math.sin(dphi / 2) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlmb / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


async def _require_dispatcher(db: AsyncSession, token: dict) -> ClinicStaff:
    """Staff with can_manage_ambulance (Doctors implicitly pass)."""
    user_type, user_id, _ = _get_context(token)
    if user_type != "staff":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Requires staff token")
    staff = (
        (await db.execute(select(ClinicStaff).filter(
            ClinicStaff.id == UUID(user_id), ClinicStaff.is_active.is_(True)
        ))).scalars().first()
    )
    if not staff:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid staff session")
    if staff.role != "Doctor" and not bool((staff.permissions or {}).get("can_manage_ambulance", False)):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Missing required permission: can_manage_ambulance",
        )
    return staff


async def _rates_for_type(db: AsyncSession, clinic_id: str, vehicle_type: str) -> tuple[float, float]:
    """Return (base_fare, per_km_rate) for a vehicle type in this clinic's fleet."""
    row = (
        (await db.execute(
            select(func.max(Ambulance.base_fare), func.max(Ambulance.per_km_rate))
            .filter(
                Ambulance.clinic_id == clinic_id,
                Ambulance.vehicle_type == vehicle_type,
                Ambulance.is_active.is_(True),
            )
        )).first()
    )
    if not row or row[0] is None:
        return (0.0, 0.0)
    return (float(row[0]), float(row[1]))


def _compute_fare(base_fare: float, per_km_rate: float, distance_km: float) -> float:
    return round(base_fare + per_km_rate * distance_km, 2)


def _notify(db: AsyncSession, patient_id, title: str, body: str) -> None:
    if patient_id is not None:
        db.add(NotificationMessage(patient_id=patient_id, title=title, body=body))


async def _get_request_or_404(db: AsyncSession, request_id: UUID, clinic_id: str) -> AmbulanceRequest:
    req = (
        (await db.execute(select(AmbulanceRequest).filter(
            AmbulanceRequest.id == request_id, AmbulanceRequest.clinic_id == clinic_id
        ))).scalars().first()
    )
    if not req:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Ambulance request not found")
    return req


def _check_patient_ownership(user_type: str, user_id: str, req: AmbulanceRequest) -> None:
    if user_type == "patient" and str(req.patient_id) != user_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot access another patient's ambulance request",
        )


# ---------------------------------------------------------------------------
# Types & fare estimate
# ---------------------------------------------------------------------------

@router.get("/types", response_model=list[VehicleTypeInfo])
async def list_vehicle_types(
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    _, _, clinic_id = _get_context(token)
    rows = (
        (await db.execute(
            select(
                Ambulance.vehicle_type,
                func.max(Ambulance.base_fare),
                func.max(Ambulance.per_km_rate),
            )
            .filter(Ambulance.clinic_id == clinic_id, Ambulance.is_active.is_(True))
            .group_by(Ambulance.vehicle_type)
        )).all()
    )
    # availability counted with a second simple query (portable across SQLite/PG)
    avail_rows = (
        (await db.execute(
            select(Ambulance.vehicle_type, func.count())
            .filter(
                Ambulance.clinic_id == clinic_id,
                Ambulance.is_active.is_(True),
                Ambulance.status == "available",
            )
            .group_by(Ambulance.vehicle_type)
        )).all()
    )
    avail = {vt: n for vt, n in avail_rows}
    return [
        VehicleTypeInfo(
            type=vt,
            label=VEHICLE_TYPE_LABELS.get(vt, vt),
            base_fare=float(base or 0),
            per_km_rate=float(rate or 0),
            available_count=int(avail.get(vt, 0)),
        )
        for vt, base, rate in rows
    ]


@router.post("/estimate", response_model=FareEstimateResponse)
async def estimate_fare(
    payload: FareEstimateRequest,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    _, _, clinic_id = _get_context(token)
    if payload.vehicle_type not in AMBULANCE_VEHICLE_TYPES:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Unknown vehicle type")

    distance = payload.distance_km
    if distance is None:
        coords = (payload.pickup_lat, payload.pickup_lng, payload.destination_lat, payload.destination_lng)
        if any(c is None for c in coords):
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="Provide distance_km or pickup and destination coordinates",
            )
        distance = haversine_km(*coords)
    distance = round(float(distance), 2)

    base_fare, per_km_rate = await _rates_for_type(db, clinic_id, payload.vehicle_type)
    return FareEstimateResponse(
        vehicle_type=payload.vehicle_type,
        base_fare=base_fare,
        per_km_rate=per_km_rate,
        distance_km=distance,
        estimated_fare=_compute_fare(base_fare, per_km_rate, distance),
    )


# ---------------------------------------------------------------------------
# Booking / requests
# ---------------------------------------------------------------------------

@router.post("/requests", response_model=AmbulanceRequestResponse, status_code=status.HTTP_201_CREATED)
async def create_request(
    payload: AmbulanceRequestCreate,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    user_type, user_id, clinic_id = _get_context(token)

    if payload.vehicle_type not in AMBULANCE_VEHICLE_TYPES:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Unknown vehicle type")
    if payload.request_type == "scheduled" and payload.scheduled_at is None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="scheduled_at is required for scheduled requests",
        )

    patient_id = payload.patient_id
    if user_type == "patient":
        if patient_id is not None and str(patient_id) != user_id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Cannot book an ambulance for another patient",
            )
        patient_id = UUID(user_id)

    if patient_id is not None:
        patient = (
            (await db.execute(select(Patient).filter(
                Patient.id == patient_id, Patient.clinic_id == clinic_id
            ))).scalars().first()
        )
        if not patient:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    distance_km = None
    estimated_fare = None
    if None not in (payload.pickup_lat, payload.pickup_lng, payload.destination_lat, payload.destination_lng):
        distance_km = round(haversine_km(
            payload.pickup_lat, payload.pickup_lng,
            payload.destination_lat, payload.destination_lng,
        ), 2)
        base_fare, per_km_rate = await _rates_for_type(db, clinic_id, payload.vehicle_type)
        estimated_fare = _compute_fare(base_fare, per_km_rate, distance_km)

    req = AmbulanceRequest(
        clinic_id=clinic_id,
        patient_id=patient_id,
        requested_by_type=user_type,
        requested_by_id=UUID(user_id),
        vehicle_type=payload.vehicle_type,
        request_type=payload.request_type,
        priority=payload.priority,
        status="requested",
        pickup_address=payload.pickup_address,
        pickup_lat=payload.pickup_lat,
        pickup_lng=payload.pickup_lng,
        destination_facility_id=payload.destination_facility_id,
        destination_address=payload.destination_address,
        destination_lat=payload.destination_lat,
        destination_lng=payload.destination_lng,
        contact_phone=payload.contact_phone,
        chief_complaint=payload.chief_complaint,
        notes=payload.notes,
        scheduled_at=payload.scheduled_at,
        distance_km=distance_km,
        estimated_fare=estimated_fare,
        requested_at=_now(),
    )
    db.add(req)
    await db.flush()

    _notify(db, patient_id, "Ambulance requested",
            f"Your {payload.vehicle_type} ambulance request has been received.")
    if user_type == "staff":
        await log_audit(
            db, staff_id=UUID(user_id), clinic_id=clinic_id,
            action="create_ambulance_request", entity_type="ambulance_request",
            entity_id=req.id, details={"vehicle_type": payload.vehicle_type},
        )
    await db.commit()
    await db.refresh(req)
    return req


@router.get("/requests", response_model=list[AmbulanceRequestResponse])
async def list_requests(
    status_filter: str | None = None,
    patient_id: UUID | None = None,
    request_type: str | None = None,
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    user_type, user_id, clinic_id = _get_context(token)
    query = select(AmbulanceRequest).filter(AmbulanceRequest.clinic_id == clinic_id)

    if user_type == "patient":
        # Force patient filter to own ID
        query = query.filter(AmbulanceRequest.patient_id == UUID(user_id))
    elif patient_id is not None:
        query = query.filter(AmbulanceRequest.patient_id == patient_id)

    if status_filter:
        query = query.filter(AmbulanceRequest.status == status_filter)
    if request_type:
        query = query.filter(AmbulanceRequest.request_type == request_type)

    query = query.order_by(AmbulanceRequest.requested_at.desc(), AmbulanceRequest.id.asc())
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()


@router.get("/requests/{request_id}", response_model=AmbulanceRequestResponse)
async def get_request(
    request_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    user_type, user_id, clinic_id = _get_context(token)
    req = await _get_request_or_404(db, request_id, clinic_id)
    _check_patient_ownership(user_type, user_id, req)
    return req


# ---------------------------------------------------------------------------
# Dispatch: assign / status / cancel
# ---------------------------------------------------------------------------

def _record_transition(db: AsyncSession, req: AmbulanceRequest, to_status: str, changed_by: UUID | None) -> None:
    db.add(AmbulanceStatusEvent(
        request_id=req.id,
        from_status=req.status,
        to_status=to_status,
        changed_by=changed_by,
    ))


@router.patch("/requests/{request_id}/assign", response_model=AmbulanceRequestResponse)
async def assign_ambulance(
    request_id: UUID,
    payload: AmbulanceAssignRequest,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    staff = await _require_dispatcher(db, token)
    _, _, clinic_id = _get_context(token)
    req = await _get_request_or_404(db, request_id, clinic_id)

    if req.status != "requested":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Cannot assign an ambulance to a request in status '{req.status}'",
        )

    ambulance = (
        (await db.execute(select(Ambulance).filter(
            Ambulance.id == payload.ambulance_id, Ambulance.clinic_id == clinic_id
        ))).scalars().first()
    )
    if not ambulance:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Ambulance not found")

    # Atomically claim the vehicle instead of check-then-set. The conditional
    # UPDATE guarded on status='available' lets only one of two concurrent
    # dispatchers flip a vehicle to 'on_trip'; the loser sees rowcount 0 and a
    # 409, so a single ambulance can never be double-dispatched. Portable and
    # lock-free — identical behaviour on SQLite and PostgreSQL.
    claim = await db.execute(
        update(Ambulance)
        .where(
            Ambulance.id == payload.ambulance_id,
            Ambulance.clinic_id == clinic_id,
            Ambulance.status == "available",
            Ambulance.is_active.is_(True),
        )
        .values(status="on_trip")
        .execution_options(synchronize_session=False)
    )
    if claim.rowcount == 0:
        # Found but not dispatchable: already on a trip / in maintenance /
        # inactive, or lost the race to a concurrent dispatcher.
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Ambulance is not available (status: {ambulance.status})",
        )

    # Only now, having won the claim, attach the vehicle to the request. Both
    # writes commit in one transaction, so the request is never left
    # half-assigned if anything below fails.
    _record_transition(db, req, "assigned", staff.id)
    req.ambulance_id = ambulance.id
    req.status = "assigned"
    req.assigned_at = _now()

    _notify(db, req.patient_id, "Ambulance assigned",
            f"Ambulance {ambulance.registration_number} ({ambulance.vehicle_type}) has been assigned to you.")
    await log_audit(
        db, staff_id=staff.id, clinic_id=req.clinic_id,
        action="assign_ambulance", entity_type="ambulance_request",
        entity_id=req.id, details={"ambulance_id": str(ambulance.id)},
    )
    await db.commit()
    await db.refresh(req)
    return req


async def _create_trip_invoice(db: AsyncSession, req: AmbulanceRequest, ambulance: Ambulance | None) -> InvoiceRecord | None:
    if req.patient_id is None:
        return None
    fare = req.final_fare if req.final_fare is not None else (req.estimated_fare or 0)
    distance = float(req.distance_km) if req.distance_km is not None else None
    description = f"Ambulance {req.vehicle_type} transport"
    if distance is not None:
        description += f" — {distance} km"
    invoice = InvoiceRecord(
        clinic_id=req.clinic_id,
        patient_id=req.patient_id,
        total_amount=float(fare),
        paid_amount=0.0,
        status="issued",
        notes=f"Ambulance trip {req.id}",
    )
    db.add(invoice)
    await db.flush()
    db.add(InvoiceLineItem(
        invoice_id=invoice.id,
        description=description,
        quantity=1,
        unit_price=float(fare),
    ))
    return invoice


@router.patch("/requests/{request_id}/status", response_model=AmbulanceRequestResponse)
async def update_request_status(
    request_id: UUID,
    payload: AmbulanceRequestStatusUpdate,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    staff = await _require_dispatcher(db, token)
    _, _, clinic_id = _get_context(token)
    req = await _get_request_or_404(db, request_id, clinic_id)

    target = payload.status
    if target not in AMBULANCE_REQUEST_STATUSES:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="Unknown status")
    if target not in VALID_TRANSITIONS.get(req.status, set()):
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Illegal transition: {req.status} → {target}",
        )
    if target == "cancelled" and not (payload.cancellation_reason or payload.note):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="cancellation_reason is required to cancel",
        )

    _record_transition(db, req, target, staff.id)
    req.status = target
    ts_field = STATUS_TIMESTAMPS.get(target)
    if ts_field:
        setattr(req, ts_field, _now())
    if payload.note:
        req.notes = (req.notes + "\n" if req.notes else "") + payload.note

    ambulance = None
    if req.ambulance_id:
        ambulance = (
            (await db.execute(select(Ambulance).filter(Ambulance.id == req.ambulance_id))).scalars().first()
        )

    if target == "completed":
        req.final_fare = req.final_fare if req.final_fare is not None else req.estimated_fare
        if ambulance:
            ambulance.status = "available"
        invoice = await _create_trip_invoice(db, req, ambulance)
        if invoice is not None:
            req.invoice_id = invoice.id
        _notify(db, req.patient_id, "Trip completed",
                "Your ambulance trip is complete. The invoice is available in the app.")
    elif target == "cancelled":
        req.cancellation_reason = payload.cancellation_reason or payload.note
        if ambulance:
            ambulance.status = "available"
        _notify(db, req.patient_id, "Ambulance request cancelled",
                f"Reason: {req.cancellation_reason}")
    else:
        _notify(db, req.patient_id, "Ambulance update", f"Trip status: {target.replace('_', ' ')}")

    await log_audit(
        db, staff_id=staff.id, clinic_id=req.clinic_id,
        action="update_ambulance_status", entity_type="ambulance_request",
        entity_id=req.id, details={"to_status": target},
    )
    await db.commit()
    await db.refresh(req)
    return req


@router.patch("/requests/{request_id}/cancel", response_model=AmbulanceRequestResponse)
async def cancel_request(
    request_id: UUID,
    payload: AmbulanceCancelRequest,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    user_type, user_id, clinic_id = _get_context(token)
    req = await _get_request_or_404(db, request_id, clinic_id)
    _check_patient_ownership(user_type, user_id, req)

    if req.status not in PATIENT_CANCELLABLE_STATUSES:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Cannot cancel a request in status '{req.status}'",
        )

    changed_by = UUID(user_id) if user_type == "staff" else None
    _record_transition(db, req, "cancelled", changed_by)
    req.status = "cancelled"
    req.cancelled_at = _now()
    req.cancellation_reason = payload.reason

    if req.ambulance_id:
        ambulance = (
            (await db.execute(select(Ambulance).filter(Ambulance.id == req.ambulance_id))).scalars().first()
        )
        if ambulance:
            ambulance.status = "available"

    _notify(db, req.patient_id, "Ambulance request cancelled", f"Reason: {payload.reason}")
    if user_type == "staff":
        await log_audit(
            db, staff_id=UUID(user_id), clinic_id=req.clinic_id,
            action="cancel_ambulance_request", entity_type="ambulance_request",
            entity_id=req.id, details={"reason": payload.reason},
        )
    await db.commit()
    await db.refresh(req)
    return req


# ---------------------------------------------------------------------------
# Location & tracking
# ---------------------------------------------------------------------------

ACTIVE_TRIP_STATUSES = (
    "assigned", "dispatched", "en_route_to_pickup", "arrived_at_pickup",
    "patient_loaded", "en_route_to_destination",
)

# Rough urban average speed used for naive ETA estimates.
AVG_SPEED_KMPH = 30.0


@router.post("/ambulances/{ambulance_id}/location", response_model=TrackingResponse)
async def update_ambulance_location(
    ambulance_id: UUID,
    payload: AmbulanceLocationUpdate,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """Driver/dispatcher location update (extension point for a driver app)."""
    staff = await _require_dispatcher(db, token)
    _, _, clinic_id = _get_context(token)

    ambulance = (
        (await db.execute(select(Ambulance).filter(
            Ambulance.id == ambulance_id, Ambulance.clinic_id == clinic_id
        ))).scalars().first()
    )
    if not ambulance:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Ambulance not found")

    ambulance.current_lat = payload.lat
    ambulance.current_lng = payload.lng
    ambulance.last_location_at = _now()

    active_request = (
        (await db.execute(select(AmbulanceRequest).filter(
            AmbulanceRequest.ambulance_id == ambulance.id,
            AmbulanceRequest.status.in_(ACTIVE_TRIP_STATUSES),
        ))).scalars().first()
    )
    if active_request:
        db.add(AmbulanceLocationPing(
            request_id=active_request.id,
            ambulance_id=ambulance.id,
            lat=payload.lat,
            lng=payload.lng,
            recorded_at=_now(),
        ))
        await tracking_hub.broadcast(str(active_request.id), {
            "type": "location",
            "lat": payload.lat,
            "lng": payload.lng,
            "status": active_request.status,
        })

    await db.commit()
    return TrackingResponse(
        request_id=active_request.id if active_request else ambulance_id,
        status=active_request.status if active_request else ambulance.status,
        lat=float(ambulance.current_lat),
        lng=float(ambulance.current_lng),
        last_location_at=ambulance.last_location_at,
        ambulance_registration=ambulance.registration_number,
        driver_name=ambulance.driver_name,
        driver_phone=ambulance.driver_phone,
    )


@router.get("/requests/{request_id}/track", response_model=TrackingResponse)
async def track_request(
    request_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """Polling fallback for live trip tracking."""
    user_type, user_id, clinic_id = _get_context(token)
    req = await _get_request_or_404(db, request_id, clinic_id)
    _check_patient_ownership(user_type, user_id, req)

    ambulance = None
    if req.ambulance_id:
        ambulance = (
            (await db.execute(select(Ambulance).filter(Ambulance.id == req.ambulance_id))).scalars().first()
        )

    lat = float(ambulance.current_lat) if ambulance and ambulance.current_lat is not None else None
    lng = float(ambulance.current_lng) if ambulance and ambulance.current_lng is not None else None

    eta_minutes = None
    if lat is not None and req.pickup_lat is not None and req.status in (
        "dispatched", "en_route_to_pickup", "assigned"
    ):
        eta_minutes = round(haversine_km(lat, lng, float(req.pickup_lat), float(req.pickup_lng)) / AVG_SPEED_KMPH * 60, 1)
    elif lat is not None and req.destination_lat is not None and req.status in (
        "patient_loaded", "en_route_to_destination"
    ):
        eta_minutes = round(haversine_km(lat, lng, float(req.destination_lat), float(req.destination_lng)) / AVG_SPEED_KMPH * 60, 1)

    return TrackingResponse(
        request_id=req.id,
        status=req.status,
        lat=lat,
        lng=lng,
        last_location_at=ambulance.last_location_at if ambulance else None,
        eta_minutes=eta_minutes,
        ambulance_registration=ambulance.registration_number if ambulance else None,
        driver_name=ambulance.driver_name if ambulance else None,
        driver_phone=ambulance.driver_phone if ambulance else None,
    )


class _TrackingHub:
    """In-memory per-request WebSocket subscriber rooms (single-process)."""

    def __init__(self) -> None:
        self._rooms: dict[str, list[WebSocket]] = defaultdict(list)

    def join(self, request_id: str, ws: WebSocket) -> None:
        self._rooms[request_id].append(ws)

    def leave(self, request_id: str, ws: WebSocket) -> None:
        try:
            self._rooms.get(request_id, []).remove(ws)
        except ValueError:
            pass
        if not self._rooms.get(request_id):
            self._rooms.pop(request_id, None)

    async def broadcast(self, request_id: str, message: dict) -> None:
        for ws in list(self._rooms.get(request_id, [])):
            try:
                await ws.send_json(message)
            except Exception:
                self.leave(request_id, ws)


tracking_hub = _TrackingHub()


@router.websocket("/track/{request_id}/ws")
async def track_websocket(
    websocket: WebSocket,
    request_id: UUID,
    db: AsyncSession = Depends(get_db),
):
    """Live tracking relay — authenticated and authorized, receive-only.

    Authenticate via the ``?token=<JWT>`` query param. The caller must belong
    to the request's clinic, and a patient may only track their **own** request.
    Clients do not push into the room: location updates are broadcast
    server-side from ``POST /ambulances/{id}/location``, so there is no
    cross-tenant location leak and no message-spoofing vector.
    """
    token_value = websocket.query_params.get("token")
    if not token_value:
        await websocket.close(code=4401)  # unauthenticated
        return
    try:
        payload = await decode_access_token(token_value, db)
    except HTTPException:
        await websocket.close(code=4401)
        return

    # Authorize against the specific request: clinic isolation + patient ownership.
    req = (
        (await db.execute(select(AmbulanceRequest).filter(
            AmbulanceRequest.id == request_id
        ))).scalars().first()
    )
    if not req or str(req.clinic_id) != str(payload.get("clinic_id")):
        await websocket.close(code=4404)  # not found / wrong tenant
        return
    if payload.get("sub_type") == "patient" and str(req.patient_id) != str(payload.get("sub")):
        await websocket.close(code=4403)  # forbidden
        return

    room = str(request_id)
    await websocket.accept()
    tracking_hub.join(room, websocket)
    try:
        while True:
            # Read only to detect disconnect; inbound client messages are
            # ignored (read-only channel — never rebroadcast).
            await websocket.receive_text()
    except WebSocketDisconnect:
        pass
    finally:
        tracking_hub.leave(room, websocket)
