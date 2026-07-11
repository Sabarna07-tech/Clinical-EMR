"""Reminders router — full CRUD with status management.

Types: follow_up | medication | appointment | lab_test | custom
Statuses: pending → completed | dismissed
"""
from __future__ import annotations

from datetime import date
from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from ..audit import log_audit
from ..database import get_db
from ..messaging import MessageChannel, get_whatsapp_sender
from ..models import ClinicStaff, Patient
from ..models import Reminder as ReminderModel
from ..notify import notify
from ..permissions import require_permission
from ..schemas import ReminderCreate, ReminderResponse
from ..security import as_uuid, get_current_user_token, verify_patient_access
from ..sms import SmsSender, get_sms_sender
from sqlalchemy import select

router = APIRouter()


async def _ensure_reminder_exists(db: AsyncSession, reminder_id: UUID, clinic_id: UUID) -> ReminderModel:
    reminder = (
        (await db.execute(select(ReminderModel)
        .filter(ReminderModel.id == reminder_id, ReminderModel.clinic_id == clinic_id))).scalars().first()
    )
    if not reminder:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Reminder not found")
    return reminder


@router.post("/", response_model=ReminderResponse, status_code=status.HTTP_201_CREATED)
async def create_reminder(
    payload: ReminderCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: AsyncSession = Depends(get_db),
    whatsapp_sender: MessageChannel = Depends(get_whatsapp_sender),
    sms_sender: SmsSender = Depends(get_sms_sender),
):
    """Create a new reminder for a patient.

    A reminder created already-due today (or overdue) notifies immediately —
    there's no background scheduler in this backend to scan for reminders
    falling due later, so a daily "dispatch due reminders" job is a tracked
    follow-up, not something this endpoint can do for a future due_date.
    """
    patient = (
        await db.execute(
            select(Patient).filter(Patient.id == payload.patient_id, Patient.clinic_id == payload.clinic_id)
        )
    ).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    valid_types = {"follow_up", "medication", "appointment", "lab_test", "custom"}
    if payload.reminder_type not in valid_types:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid reminder type. Must be one of: {', '.join(sorted(valid_types))}",
        )

    reminder = ReminderModel(
        clinic_id=payload.clinic_id,
        patient_id=payload.patient_id,
        created_by=current_user.id,
        reminder_type=payload.reminder_type,
        title=payload.title,
        description=payload.description,
        due_date=payload.due_date,
        status="pending",
    )
    db.add(reminder)

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=payload.clinic_id,
        action="create_reminder",
        entity_type="reminder",
        entity_id=reminder.id,
        details={"patient_id": str(payload.patient_id), "type": payload.reminder_type},
    )

    if payload.due_date <= date.today():
        await notify(
            db,
            event="appointment_reminder",
            patient=patient,
            context={"title": payload.title, "due_date": str(payload.due_date)},
            whatsapp_sender=whatsapp_sender,
            sms_sender=sms_sender,
        )

    await db.commit()
    await db.refresh(reminder)
    return reminder


@router.get("/", response_model=list[ReminderResponse])
async def list_reminders(
    clinic_id: UUID | None = Query(default=None),
    patient_id: Optional[UUID] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    reminder_type: Optional[str] = Query(default=None),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """List reminders with optional filters."""
    actual_clinic_id = token.get("clinic_id")
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
    verify_patient_access(token, patient_id or token.get("sub"), actual_clinic_id)
    actual_clinic_id = as_uuid(actual_clinic_id)
    patient_id = as_uuid(patient_id)
    query = select(ReminderModel).filter(ReminderModel.clinic_id == actual_clinic_id)
    if patient_id:
        query = query.filter(ReminderModel.patient_id == patient_id)
    if status_filter:
        query = query.filter(ReminderModel.status == status_filter)
    if reminder_type:
        query = query.filter(ReminderModel.reminder_type == reminder_type)
    query = query.order_by(ReminderModel.due_date.asc(), ReminderModel.id.asc())
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()


@router.patch("/{reminder_id}/complete", response_model=ReminderResponse)
async def complete_reminder(
    reminder_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: AsyncSession = Depends(get_db),
):
    """Mark a reminder as completed."""
    actual_clinic_id = current_user.clinic_id
    reminder = await _ensure_reminder_exists(db, reminder_id, actual_clinic_id)
    reminder.status = "completed"

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="complete_reminder",
        entity_type="reminder",
        entity_id=reminder.id,
    )
    await db.commit()
    await db.refresh(reminder)
    return reminder


@router.patch("/{reminder_id}/dismiss", response_model=ReminderResponse)
async def dismiss_reminder(
    reminder_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: AsyncSession = Depends(get_db),
):
    """Mark a reminder as dismissed."""
    actual_clinic_id = current_user.clinic_id
    reminder = await _ensure_reminder_exists(db, reminder_id, actual_clinic_id)
    reminder.status = "dismissed"

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="dismiss_reminder",
        entity_type="reminder",
        entity_id=reminder.id,
    )
    await db.commit()
    await db.refresh(reminder)
    return reminder


@router.delete("/{reminder_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_reminder(
    reminder_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: AsyncSession = Depends(get_db),
):
    """Delete a reminder."""
    actual_clinic_id = current_user.clinic_id
    reminder = await _ensure_reminder_exists(db, reminder_id, actual_clinic_id)

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="delete_reminder",
        entity_type="reminder",
        entity_id=reminder.id,
    )
    await db.delete(reminder)
    await db.commit()
    return None
