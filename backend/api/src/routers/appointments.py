"""Appointments router with strict clinic isolation and JWT authorization."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..messaging import MessageChannel, get_whatsapp_sender
from ..models import Appointment, ClinicStaff, Patient
from ..notify import notify
from ..schemas import AppointmentCreate, AppointmentResponse
from ..security import as_uuid, get_current_user_token
from ..sms import SmsSender, get_sms_sender
from sqlalchemy import select

router = APIRouter()

def _get_context(token: dict) -> tuple[str, str, UUID]:
    """Returns (user_type, user_id, clinic_id) from token.

    clinic_id is returned as a UUID so it binds correctly against the UUID
    column on every dialect (the raw string trips the UUID bind processor on
    SQLite); this mirrors every other router via the shared ``as_uuid`` helper.
    """
    return (
        token.get("sub_type"),
        str(token.get("sub")),
        as_uuid(token.get("clinic_id")),
    )

@router.get("/", response_model=list[AppointmentResponse])
async def list_appointments(
    appointment_date: str | None = None,
    patient_id: UUID | None = None,
    doctor_id: UUID | None = None,
    status_filter: str | None = None,
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    user_type, user_id, clinic_id = _get_context(token)

    query = select(Appointment).filter(Appointment.clinic_id == clinic_id)

    if user_type == "patient":
        # Force patient filter to own ID
        query = query.filter(Appointment.patient_id == user_id)
    elif patient_id is not None:
        query = query.filter(Appointment.patient_id == patient_id)

    if appointment_date:
        query = query.filter(Appointment.appointment_date == appointment_date)
    if doctor_id is not None:
        query = query.filter(Appointment.doctor_id == doctor_id)
    if status_filter:
        query = query.filter(Appointment.status == status_filter)

    query = query.order_by(
        Appointment.appointment_date.desc(),
        Appointment.appointment_time.desc(),
        Appointment.id.asc(),
    )
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()


@router.post("/", response_model=AppointmentResponse, status_code=status.HTTP_201_CREATED)
async def create_appointment(
    appt: AppointmentCreate, 
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)

    # Force clinic_id from token to prevent cross-tenant creation
    appt.clinic_id = clinic_id
        
    if user_type == "patient" and str(appt.patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot create appointment for another patient")

    if not (await db.execute(select(Patient).filter(Patient.id == appt.patient_id, Patient.clinic_id == appt.clinic_id))).scalars().first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    doctor = (
        (await db.execute(select(ClinicStaff)
        .filter(
            ClinicStaff.id == appt.doctor_id,
            ClinicStaff.clinic_id == appt.clinic_id,
            ClinicStaff.role == "Doctor",
        ))).scalars().first()
    )
    if not doctor:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Doctor not found")

    # Reject double-booking: the same doctor cannot hold two active appointments
    # for one date+time. Cancelled/rejected slots are free to re-book. This is
    # the fast-path check; the partial unique index is the race-safe backstop.
    conflict = (
        await db.execute(
            select(Appointment).filter(
                Appointment.clinic_id == appt.clinic_id,
                Appointment.doctor_id == appt.doctor_id,
                Appointment.appointment_date == appt.appointment_date,
                Appointment.appointment_time == appt.appointment_time,
                Appointment.status.notin_(("cancelled", "rejected")),
            )
        )
    ).scalars().first()
    if conflict:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="This doctor already has an appointment at that date and time.",
        )

    db_appt = Appointment(**appt.model_dump())
    db.add(db_appt)
    try:
        await db.commit()
    except IntegrityError as exc:
        # A concurrent request won the race and tripped the partial unique index.
        # Surface the same 409 as the fast-path check above.
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="This doctor already has an appointment at that date and time.",
        ) from exc
    await db.refresh(db_appt)
    return db_appt


async def _get_appointment_or_404(db: AsyncSession, appointment_id: UUID, clinic_id: str) -> Appointment:
    appt = (
        (await db.execute(select(Appointment)
        .filter(Appointment.id == appointment_id, Appointment.clinic_id == clinic_id))).scalars().first()
    )
    if not appt:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Appointment not found")
    return appt


@router.get("/{appointment_id}", response_model=AppointmentResponse)
async def get_appointment(
    appointment_id: UUID, 
    token: dict = Depends(get_current_user_token), 
    db: AsyncSession = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    appt = await _get_appointment_or_404(db, appointment_id, clinic_id)
    
    if user_type == "patient" and str(appt.patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access another patient's appointment")
        
    return appt


@router.patch("/{appointment_id}/cancel", response_model=AppointmentResponse)
async def cancel_appointment(
    appointment_id: UUID, 
    token: dict = Depends(get_current_user_token), 
    db: AsyncSession = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    appt = await _get_appointment_or_404(db, appointment_id, clinic_id)
    
    if user_type == "patient" and str(appt.patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot cancel another patient's appointment")
        
    appt.status = "cancelled"
    await db.commit()
    await db.refresh(appt)
    return appt


@router.patch("/{appointment_id}/approve", response_model=AppointmentResponse)
async def approve_appointment(
    appointment_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
    whatsapp_sender: MessageChannel = Depends(get_whatsapp_sender),
    sms_sender: SmsSender = Depends(get_sms_sender),
):
    user_type, user_id, clinic_id = _get_context(token)
    if user_type == "patient":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Patients cannot approve appointments")

    appt = await _get_appointment_or_404(db, appointment_id, clinic_id)
    appt.status = "approved"

    patient = (
        await db.execute(select(Patient).filter(Patient.id == appt.patient_id))
    ).scalars().first()
    if patient is not None:
        await notify(
            db,
            event="appointment_confirmed",
            patient=patient,
            context={
                "appointment_date": str(appt.appointment_date),
                "appointment_time": appt.appointment_time,
            },
            whatsapp_sender=whatsapp_sender,
            sms_sender=sms_sender,
        )

    await db.commit()
    await db.refresh(appt)
    return appt


@router.patch("/{appointment_id}/reject", response_model=AppointmentResponse)
async def reject_appointment(
    appointment_id: UUID, 
    token: dict = Depends(get_current_user_token), 
    db: AsyncSession = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    if user_type == "patient":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Patients cannot reject appointments")
        
    appt = await _get_appointment_or_404(db, appointment_id, clinic_id)
    appt.status = "rejected"
    await db.commit()
    await db.refresh(appt)
    return appt
