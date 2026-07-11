"""OPD queue / token management router.

Token numbering is per (clinic_id, doctor_id, service_date), issued by
front desk/doctor staff; patients see their own token's live position and a
rough wait estimate. Live updates: an in-process WebSocket room per
clinic+doctor queue (mirrors ambulance.py's tracking hub — single-instance
constraint, see docs/ARCHITECTURE.md) plus a GET /now-serving polling
fallback for clients that don't hold a socket open.
"""
from __future__ import annotations

from collections import defaultdict
from datetime import date, datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, WebSocket, WebSocketDisconnect, status
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..messaging import MessageChannel, get_whatsapp_sender
from ..models import Appointment, ClinicStaff, Patient, Visit
from ..notify import notify
from ..permissions import require_permission
from ..queue_models import QUEUE_ACTIVE_STATUSES, QueueToken
from ..queue_schemas import (
    MyTokenResponse,
    NowServingResponse,
    QueueTokenCreate,
    QueueTokenResponse,
    QueueTokenStatusUpdate,
)
from ..security import as_uuid, decode_access_token, get_current_user_token
from ..sms import SmsSender, get_sms_sender

router = APIRouter()

# Rough per-patient consult time used for the naive wait estimate shown to
# patients (position x this). Not configurable per doctor/specialty yet — an
# honest placeholder rather than a false-precision model.
AVG_SERVICE_MINUTES = 10.0

# Valid forward transitions accepted by PATCH .../status. `call` is its own
# dedicated endpoint that always drives waiting -> called.
VALID_TRANSITIONS: dict[str, set[str]] = {
    "waiting": {"called", "skipped", "no_show"},
    "called": {"in_service", "no_show", "waiting"},  # waiting = "recall later"
    "in_service": {"completed"},
    "completed": set(),
    "skipped": {"waiting"},  # re-queue
    "no_show": {"waiting"},  # re-queue
}


def _get_context(token: dict) -> tuple[str, str, UUID]:
    """Returns (user_type, user_id, clinic_id); clinic_id as a UUID so it
    binds correctly against the UUID column on every dialect."""
    return (token.get("sub_type"), str(token.get("sub")), as_uuid(token.get("clinic_id")))


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _sort_key(tok: QueueToken) -> tuple[int, int]:
    """Urgent first, then ascending token number."""
    return (0 if tok.priority == "urgent" else 1, tok.token_number)


async def _next_token_number(db: AsyncSession, clinic_id, doctor_id, service_date_value) -> int:
    current_max = (
        await db.execute(
            select(func.max(QueueToken.token_number)).filter(
                QueueToken.clinic_id == clinic_id,
                QueueToken.doctor_id == doctor_id,
                QueueToken.service_date == service_date_value,
            )
        )
    ).scalar()
    return (current_max or 0) + 1


async def _get_token_or_404(db: AsyncSession, token_id: UUID, clinic_id: UUID) -> QueueToken:
    tok = (
        (await db.execute(select(QueueToken).filter(
            QueueToken.id == token_id, QueueToken.clinic_id == clinic_id
        ))).scalars().first()
    )
    if not tok:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Queue token not found")
    return tok


def _check_patient_ownership(user_type: str, user_id: str, tok: QueueToken) -> None:
    if user_type == "patient" and str(tok.patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access another patient's token")


async def _position_and_wait(db: AsyncSession, tok: QueueToken) -> tuple[int, float | None]:
    """`position` = how many active tokens are ahead of this one in its queue
    (0 = next up / currently being served). `None` wait once the token is no
    longer waiting/called."""
    if tok.status not in QUEUE_ACTIVE_STATUSES:
        return 0, None
    active = (
        (await db.execute(select(QueueToken).filter(
            QueueToken.clinic_id == tok.clinic_id,
            QueueToken.doctor_id == tok.doctor_id,
            QueueToken.service_date == tok.service_date,
            QueueToken.status.in_(QUEUE_ACTIVE_STATUSES),
        ))).scalars().all()
    )
    ordered = sorted(active, key=_sort_key)
    position = next((i for i, t in enumerate(ordered) if t.id == tok.id), 0)
    return position, position * AVG_SERVICE_MINUTES


@router.post("/tokens", response_model=QueueTokenResponse, status_code=status.HTTP_201_CREATED)
async def issue_token(
    payload: QueueTokenCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: AsyncSession = Depends(get_db),
):
    """Issue the next token for a doctor's (or the general) queue.

    From an existing appointment (patient_id/doctor_id default from it when
    not given explicitly) or a walk-in (patient_id, or patient_name for
    someone with no patient record yet).
    """
    clinic_id = current_user.clinic_id
    service_date_value = payload.service_date or date.today()
    doctor_id = payload.doctor_id
    patient_id = payload.patient_id
    appointment_id = payload.appointment_id

    if appointment_id is not None:
        appt = (
            (await db.execute(select(Appointment).filter(
                Appointment.id == appointment_id, Appointment.clinic_id == clinic_id
            ))).scalars().first()
        )
        if not appt:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Appointment not found")
        doctor_id = doctor_id or appt.doctor_id
        patient_id = patient_id or appt.patient_id

    if doctor_id is not None:
        doctor = (
            (await db.execute(select(ClinicStaff).filter(
                ClinicStaff.id == doctor_id, ClinicStaff.clinic_id == clinic_id, ClinicStaff.role == "Doctor",
            ))).scalars().first()
        )
        if not doctor:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Doctor not found")

    patient = None
    if patient_id is not None:
        patient = (
            (await db.execute(select(Patient).filter(
                Patient.id == patient_id, Patient.clinic_id == clinic_id
            ))).scalars().first()
        )
        if not patient:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
    elif not (payload.patient_name or "").strip():
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="A walk-in token needs patient_name when no patient_id is given",
        )

    if payload.priority not in ("normal", "urgent"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="priority must be 'normal' or 'urgent'")

    token_number = await _next_token_number(db, clinic_id, doctor_id, service_date_value)
    tok = QueueToken(
        clinic_id=clinic_id,
        doctor_id=doctor_id,
        patient_id=patient_id,
        patient_name=payload.patient_name or (patient.name if patient else None),
        appointment_id=appointment_id,
        service_date=service_date_value,
        token_number=token_number,
        status="waiting",
        priority=payload.priority,
        notes=payload.notes,
    )
    db.add(tok)
    try:
        await db.commit()
    except IntegrityError:
        # A concurrent issue for the same doctor+day won the race on this
        # token_number slot — same pattern as appointments.py's double-book
        # guard: surface a 409 so the caller retries rather than silently
        # colliding.
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Could not issue a token slot right now; please retry.",
        )
    await db.refresh(tok)
    await _broadcast_queue(clinic_id, doctor_id, "issued", tok)
    return tok


@router.get("/tokens", response_model=list[QueueTokenResponse])
async def list_tokens(
    doctor_id: UUID | None = Query(default=None),
    status_filter: str | None = Query(default=None, alias="status"),
    service_date_param: date | None = Query(default=None, alias="service_date"),
    patient_id: UUID | None = Query(default=None),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """List queue tokens with optional filters. A patient caller is always
    forced to their own tokens, mirroring list_appointments."""
    user_type, user_id, clinic_id = _get_context(token)
    if user_type == "patient":
        patient_id = as_uuid(user_id)

    query = select(QueueToken).filter(QueueToken.clinic_id == clinic_id)
    if doctor_id is not None:
        query = query.filter(QueueToken.doctor_id == doctor_id)
    if status_filter:
        query = query.filter(QueueToken.status == status_filter)
    if service_date_param:
        query = query.filter(QueueToken.service_date == service_date_param)
    if patient_id is not None:
        query = query.filter(QueueToken.patient_id == patient_id)
    query = query.order_by(QueueToken.service_date.desc(), QueueToken.token_number.asc())
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()


@router.get("/tokens/me", response_model=MyTokenResponse)
async def get_my_token(
    service_date_param: date | None = Query(default=None, alias="service_date"),
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """The calling patient's own (most recent) token for a service date,
    defaulting to today, with live position + rough wait."""
    user_type, user_id, clinic_id = _get_context(token)
    if user_type != "patient":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only patients have a 'my token'")

    target_date = service_date_param or date.today()
    tok = (
        (await db.execute(
            select(QueueToken)
            .filter(
                QueueToken.clinic_id == clinic_id,
                QueueToken.patient_id == as_uuid(user_id),
                QueueToken.service_date == target_date,
            )
            .order_by(QueueToken.issued_at.desc())
        )).scalars().first()
    )
    if not tok:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No queue token for that date")

    position, wait = await _position_and_wait(db, tok)
    return MyTokenResponse(
        **QueueTokenResponse.model_validate(tok).model_dump(),
        position=position,
        estimated_wait_minutes=wait,
    )


@router.get("/tokens/{token_id}", response_model=QueueTokenResponse)
async def get_token(
    token_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    user_type, user_id, clinic_id = _get_context(token)
    tok = await _get_token_or_404(db, token_id, clinic_id)
    _check_patient_ownership(user_type, user_id, tok)
    return tok


@router.patch("/tokens/{token_id}/call", response_model=QueueTokenResponse)
async def call_token(
    token_id: UUID,
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: AsyncSession = Depends(get_db),
    whatsapp_sender: MessageChannel = Depends(get_whatsapp_sender),
    sms_sender: SmsSender = Depends(get_sms_sender),
):
    """Call the next patient: waiting -> called, stamps called_at, notifies
    the patient ("it's your turn"), and broadcasts to the live queue room."""
    tok = await _get_token_or_404(db, token_id, current_user.clinic_id)
    if tok.status != "waiting":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Cannot call a token in status '{tok.status}'",
        )
    tok.status = "called"
    tok.called_at = _now()

    if tok.patient_id is not None:
        patient = (
            (await db.execute(select(Patient).filter(Patient.id == tok.patient_id))).scalars().first()
        )
        if patient is not None:
            await notify(
                db,
                event="queue_token_called",
                patient=patient,
                context={"token_number": str(tok.token_number)},
                whatsapp_sender=whatsapp_sender,
                sms_sender=sms_sender,
            )

    await db.commit()
    await db.refresh(tok)
    await _broadcast_queue(current_user.clinic_id, tok.doctor_id, "called", tok)
    return tok


@router.patch("/tokens/{token_id}/status", response_model=QueueTokenResponse)
async def update_token_status(
    token_id: UUID,
    payload: QueueTokenStatusUpdate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: AsyncSession = Depends(get_db),
):
    """Advance a token through in_service/completed, or skip/no_show/re-queue."""
    tok = await _get_token_or_404(db, token_id, current_user.clinic_id)
    allowed = VALID_TRANSITIONS.get(tok.status, set())
    if payload.status not in allowed:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Cannot transition from '{tok.status}' to '{payload.status}'",
        )

    if payload.status == "called":
        tok.called_at = _now()
    elif payload.status == "in_service":
        tok.served_at = _now()
    elif payload.status == "completed":
        tok.completed_at = _now()
        if payload.visit_id is not None:
            visit = (
                (await db.execute(select(Visit).filter(
                    Visit.id == payload.visit_id, Visit.clinic_id == current_user.clinic_id,
                ))).scalars().first()
            )
            if not visit:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Visit not found")
            tok.visit_id = visit.id

    tok.status = payload.status
    await db.commit()
    await db.refresh(tok)
    await _broadcast_queue(current_user.clinic_id, tok.doctor_id, "status", tok)
    return tok


@router.get("/now-serving", response_model=NowServingResponse)
async def now_serving(
    doctor_id: UUID | None = Query(default=None),
    service_date_param: date | None = Query(default=None, alias="service_date"),
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """Current + next-few tokens for a doctor's (or the general) queue.

    Polling fallback for clients that don't hold the WebSocket open; also
    what a front-desk/waiting-room display would poll. Viewable by any
    authenticated member of the clinic (staff or patient) — this is a public
    waiting-room display, not per-patient secret data.
    """
    _, _, clinic_id = _get_context(token)
    target_date = service_date_param or date.today()

    candidates = (
        (await db.execute(select(QueueToken).filter(
            QueueToken.clinic_id == clinic_id,
            QueueToken.doctor_id == doctor_id,
            QueueToken.service_date == target_date,
            QueueToken.status.in_(("called", "in_service")),
        ))).scalars().all()
    )
    in_service = [t for t in candidates if t.status == "in_service"]
    called = [t for t in candidates if t.status == "called"]
    current = None
    if in_service:
        current = max(in_service, key=lambda t: t.served_at or t.called_at or t.issued_at)
    elif called:
        current = max(called, key=lambda t: t.called_at or t.issued_at)

    waiting = (
        (await db.execute(select(QueueToken).filter(
            QueueToken.clinic_id == clinic_id,
            QueueToken.doctor_id == doctor_id,
            QueueToken.service_date == target_date,
            QueueToken.status == "waiting",
        ))).scalars().all()
    )
    next_up = sorted(waiting, key=_sort_key)[:5]

    return NowServingResponse(
        doctor_id=doctor_id, service_date=target_date, current=current, next_up=next_up,
    )


# ---------------------------------------------------------------------------
# Live updates
# ---------------------------------------------------------------------------

class _QueueHub:
    """In-memory per clinic+doctor queue WebSocket subscriber rooms
    (single-process — see docs/ARCHITECTURE.md's single-instance constraint)."""

    def __init__(self) -> None:
        self._rooms: dict[str, list[WebSocket]] = defaultdict(list)

    def join(self, room: str, ws: WebSocket) -> None:
        self._rooms[room].append(ws)

    def leave(self, room: str, ws: WebSocket) -> None:
        try:
            self._rooms.get(room, []).remove(ws)
        except ValueError:
            pass
        if not self._rooms.get(room):
            self._rooms.pop(room, None)

    async def broadcast(self, room: str, message: dict) -> None:
        for ws in list(self._rooms.get(room, [])):
            try:
                await ws.send_json(message)
            except Exception:
                self.leave(room, ws)


queue_hub = _QueueHub()


def _room_key(clinic_id, doctor_id) -> str:
    return f"{clinic_id}:{doctor_id or 'general'}"


async def _broadcast_queue(clinic_id, doctor_id, event: str, tok: QueueToken) -> None:
    await queue_hub.broadcast(_room_key(clinic_id, doctor_id), {
        "type": event,
        "token_id": str(tok.id),
        "token_number": tok.token_number,
        "status": tok.status,
    })


@router.websocket("/ws")
async def queue_websocket(
    websocket: WebSocket,
    doctor_id: UUID | None = None,
    db: AsyncSession = Depends(get_db),
):
    """Live queue relay — authenticated, clinic-scoped, receive-only.

    Authenticate via ``?token=<JWT>``. Any authenticated member of the
    clinic (staff or patient) may subscribe to that clinic's queue room —
    this mirrors a real waiting-room display, not a per-patient secret.
    Clients do not push into the room: updates are broadcast server-side
    from the call/status-change endpoints above.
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

    clinic_id = payload.get("clinic_id")
    if not clinic_id:
        await websocket.close(code=4401)
        return

    room = _room_key(clinic_id, doctor_id)
    await websocket.accept()
    queue_hub.join(room, websocket)
    try:
        while True:
            # Read only to detect disconnect; inbound client messages are
            # ignored (read-only channel — never rebroadcast).
            await websocket.receive_text()
    except WebSocketDisconnect:
        pass
    finally:
        queue_hub.leave(room, websocket)
