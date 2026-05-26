"""Reminders router — full CRUD with status management.

Types: follow_up | medication | appointment | lab_test | custom
Statuses: pending → completed | dismissed
"""
from __future__ import annotations

from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from ..audit import log_audit
from ..database import get_db
from ..models import ClinicStaff, Patient
from ..models import Reminder as ReminderModel
from ..permissions import require_permission
from ..schemas import ReminderCreate, ReminderResponse
from ..security import get_current_user_token, verify_patient_access

router = APIRouter()


def _ensure_reminder_exists(db: Session, reminder_id: UUID, clinic_id: UUID) -> ReminderModel:
    reminder = (
        db.query(ReminderModel)
        .filter(ReminderModel.id == reminder_id, ReminderModel.clinic_id == clinic_id)
        .first()
    )
    if not reminder:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Reminder not found")
    return reminder


@router.post("/", response_model=ReminderResponse, status_code=status.HTTP_201_CREATED)
def create_reminder(
    payload: ReminderCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: Session = Depends(get_db),
):
    """Create a new reminder for a patient."""
    if not db.query(Patient).filter(Patient.id == payload.patient_id, Patient.clinic_id == payload.clinic_id).first():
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

    log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=payload.clinic_id,
        action="create_reminder",
        entity_type="reminder",
        entity_id=reminder.id,
        details={"patient_id": str(payload.patient_id), "type": payload.reminder_type},
    )
    db.commit()
    db.refresh(reminder)
    return reminder


@router.get("/", response_model=list[ReminderResponse])
def list_reminders(
    clinic_id: UUID | None = Query(default=None),
    patient_id: Optional[UUID] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    reminder_type: Optional[str] = Query(default=None),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """List reminders with optional filters."""
    actual_clinic_id = token.get("clinic_id")
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
    verify_patient_access(token, patient_id or token.get("sub"), actual_clinic_id)
    query = db.query(ReminderModel).filter(ReminderModel.clinic_id == actual_clinic_id)
    if patient_id:
        query = query.filter(ReminderModel.patient_id == patient_id)
    if status_filter:
        query = query.filter(ReminderModel.status == status_filter)
    if reminder_type:
        query = query.filter(ReminderModel.reminder_type == reminder_type)
    return query.order_by(ReminderModel.due_date.asc()).offset(skip).limit(limit).all()


@router.patch("/{reminder_id}/complete", response_model=ReminderResponse)
def complete_reminder(
    reminder_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: Session = Depends(get_db),
):
    """Mark a reminder as completed."""
    actual_clinic_id = current_user.clinic_id
    reminder = _ensure_reminder_exists(db, reminder_id, actual_clinic_id)
    reminder.status = "completed"

    log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="complete_reminder",
        entity_type="reminder",
        entity_id=reminder.id,
    )
    db.commit()
    db.refresh(reminder)
    return reminder


@router.patch("/{reminder_id}/dismiss", response_model=ReminderResponse)
def dismiss_reminder(
    reminder_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: Session = Depends(get_db),
):
    """Mark a reminder as dismissed."""
    actual_clinic_id = current_user.clinic_id
    reminder = _ensure_reminder_exists(db, reminder_id, actual_clinic_id)
    reminder.status = "dismissed"

    log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="dismiss_reminder",
        entity_type="reminder",
        entity_id=reminder.id,
    )
    db.commit()
    db.refresh(reminder)
    return reminder


@router.delete("/{reminder_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_reminder(
    reminder_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: Session = Depends(get_db),
):
    """Delete a reminder."""
    actual_clinic_id = current_user.clinic_id
    reminder = _ensure_reminder_exists(db, reminder_id, actual_clinic_id)

    log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="delete_reminder",
        entity_type="reminder",
        entity_id=reminder.id,
    )
    db.delete(reminder)
    db.commit()
    return None
