"""Telehealth router — teleconsult session lifecycle plus WebRTC signaling.

The signaling endpoint is a lightweight relay: peers (doctor and patient)
join a session room over WebSocket and exchange SDP offers/answers and ICE
candidates as opaque JSON messages. Media flows peer-to-peer via WebRTC.
"""
from __future__ import annotations

from collections import defaultdict
from datetime import datetime, timezone
from uuid import UUID

from fastapi import (
    APIRouter,
    Depends,
    HTTPException,
    WebSocket,
    WebSocketDisconnect,
    status,
)
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import ClinicStaff, Patient, TeleconsultSession
from ..schemas import TeleconsultSessionResponse
from ..security import decode_access_token, get_current_staff_user, get_current_user_token

router = APIRouter()


class TeleconsultSessionCreate(BaseModel):
    patient_id: UUID
    appointment_id: UUID | None = None


@router.post("/sessions", response_model=TeleconsultSessionResponse, status_code=status.HTTP_201_CREATED)
async def create_session(
    payload: TeleconsultSessionCreate,
    staff: ClinicStaff = Depends(get_current_staff_user),
    db: AsyncSession = Depends(get_db),
):
    patient = (
        (await db.execute(
            select(Patient).filter(
                Patient.id == payload.patient_id,
                Patient.clinic_id == staff.clinic_id,
            )
        )).scalars().first()
    )
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found for clinic")

    session = TeleconsultSession(
        clinic_id=staff.clinic_id,
        patient_id=payload.patient_id,
        doctor_id=staff.id,
        appointment_id=payload.appointment_id,
        status="scheduled",
    )
    db.add(session)
    await db.commit()
    await db.refresh(session)
    return session


async def _get_session_or_404(db: AsyncSession, session_id: UUID) -> TeleconsultSession:
    session = (
        (await db.execute(
            select(TeleconsultSession).filter(TeleconsultSession.id == session_id)
        )).scalars().first()
    )
    if not session:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Session not found")
    return session


def _verify_session_party(token: dict, session: TeleconsultSession) -> None:
    sub = str(token.get("sub"))
    sub_type = token.get("sub_type")
    if sub_type == "staff" and str(token.get("clinic_id")) == str(session.clinic_id):
        return
    if sub_type == "patient" and sub == str(session.patient_id):
        return
    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Not a party to this session")


@router.get("/sessions/{session_id}", response_model=TeleconsultSessionResponse)
async def get_session(
    session_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    session = await _get_session_or_404(db, session_id)
    _verify_session_party(token, session)
    return session


@router.get("/sessions/by-appointment/{appointment_id}", response_model=TeleconsultSessionResponse)
async def get_session_by_appointment(
    appointment_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    session = (
        (await db.execute(
            select(TeleconsultSession)
            .filter(TeleconsultSession.appointment_id == appointment_id)
            .order_by(TeleconsultSession.started_at.desc().nulls_last())
        )).scalars().first()
    )
    if not session:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No session for appointment")
    _verify_session_party(token, session)
    return session


@router.post("/sessions/{session_id}/start", response_model=TeleconsultSessionResponse)
async def start_session(
    session_id: UUID,
    staff: ClinicStaff = Depends(get_current_staff_user),
    db: AsyncSession = Depends(get_db),
):
    session = await _get_session_or_404(db, session_id)
    if session.clinic_id != staff.clinic_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Session belongs to another clinic")
    session.status = "active"
    session.started_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(session)
    return session


@router.post("/sessions/{session_id}/end", response_model=TeleconsultSessionResponse)
async def end_session(
    session_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    session = await _get_session_or_404(db, session_id)
    _verify_session_party(token, session)
    session.status = "completed"
    session.ended_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(session)
    return session


class _SignalingHub:
    """In-memory per-session WebSocket rooms (single-process deployment)."""

    def __init__(self) -> None:
        self._rooms: dict[str, dict[str, WebSocket]] = defaultdict(dict)

    async def join(self, session_id: str, peer_id: str, ws: WebSocket) -> None:
        self._rooms[session_id][peer_id] = ws
        await self.broadcast(session_id, peer_id, {"type": "peer-joined", "peer": peer_id})

    def leave(self, session_id: str, peer_id: str) -> None:
        self._rooms.get(session_id, {}).pop(peer_id, None)
        if not self._rooms.get(session_id):
            self._rooms.pop(session_id, None)

    async def broadcast(self, session_id: str, sender_id: str, message: dict) -> None:
        for peer_id, ws in list(self._rooms.get(session_id, {}).items()):
            if peer_id == sender_id:
                continue
            try:
                await ws.send_json(message)
            except Exception:
                self.leave(session_id, peer_id)


hub = _SignalingHub()


@router.websocket("/{session_id}/signal")
async def signaling(
    websocket: WebSocket,
    session_id: UUID,
    db: AsyncSession = Depends(get_db),
):
    """WebRTC signaling relay — authenticated **and** authorized.

    Authenticate via the ``?token=<JWT>`` query param (``db`` is passed so
    revoked/blacklisted tokens are rejected). The caller must belong to the
    session's clinic and be one of its two parties — the assigned doctor
    (``staff`` sub == ``doctor_id``) or the patient (``patient`` sub ==
    ``patient_id``). Relay stays bidirectional, but only between those two
    peers: the peer id is the authenticated role, so the room is capped at two
    (a reconnecting role replaces its own socket) and ``from`` can never be
    spoofed from client-supplied fields.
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

    # Authorize against the specific session: clinic isolation + participant id.
    session = (
        (await db.execute(
            select(TeleconsultSession).filter(TeleconsultSession.id == session_id)
        )).scalars().first()
    )
    if not session or str(session.clinic_id) != str(payload.get("clinic_id")):
        await websocket.close(code=4404)  # not found / wrong tenant
        return

    sub = str(payload.get("sub"))
    sub_type = payload.get("sub_type")
    if sub_type == "patient" and sub == str(session.patient_id):
        peer_id = "patient"
    elif sub_type == "staff" and sub == str(session.doctor_id):
        peer_id = "doctor"
    else:
        await websocket.close(code=4403)  # forbidden — not a party to this session
        return

    room = str(session_id)

    await websocket.accept()
    await hub.join(room, peer_id, websocket)
    try:
        while True:
            message = await websocket.receive_json()
            if not isinstance(message, dict):
                continue
            # Stamp the authenticated role — never trust a client-supplied `from`.
            message["from"] = peer_id
            await hub.broadcast(room, peer_id, message)
    except WebSocketDisconnect:
        pass
    finally:
        hub.leave(room, peer_id)
        await hub.broadcast(room, peer_id, {"type": "peer-left", "peer": peer_id})
