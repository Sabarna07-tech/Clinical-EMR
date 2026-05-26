"""Appointments router with strict clinic isolation and JWT authorization."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import Appointment, ClinicStaff, Patient
from ..schemas import AppointmentCreate, AppointmentResponse
from ..security import get_current_user_token

router = APIRouter()

def _get_context(token: dict) -> tuple[str, str, str]:
    """Returns (user_type, user_id, clinic_id) from token."""
    return (
        token.get("sub_type"),
        str(token.get("sub")),
        str(token.get("clinic_id"))
    )

@router.get("/", response_model=list[AppointmentResponse])
def list_appointments(
    appointment_date: str | None = None,
    patient_id: UUID | None = None,
    doctor_id: UUID | None = None,
    status_filter: str | None = None,
    skip: int = 0,
    limit: int = 50,
    token: dict = Depends(get_current_user_token),
    db: Session = Depends(get_db),
):
    user_type, user_id, clinic_id = _get_context(token)
    
    query = db.query(Appointment).filter(Appointment.clinic_id == clinic_id)
    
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
        
    return query.offset(skip).limit(limit).all()


@router.post("/", response_model=AppointmentResponse, status_code=status.HTTP_201_CREATED)
def create_appointment(
    appt: AppointmentCreate, 
    token: dict = Depends(get_current_user_token),
    db: Session = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    
    # Force clinic_id from token to prevent cross-tenant creation
    appt.clinic_id = UUID(clinic_id)
        
    if user_type == "patient" and str(appt.patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot create appointment for another patient")

    if not db.query(Patient).filter(Patient.id == appt.patient_id, Patient.clinic_id == appt.clinic_id).first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    doctor = (
        db.query(ClinicStaff)
        .filter(
            ClinicStaff.id == appt.doctor_id,
            ClinicStaff.clinic_id == appt.clinic_id,
            ClinicStaff.role == "Doctor",
        )
        .first()
    )
    if not doctor:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Doctor not found")

    db_appt = Appointment(**appt.model_dump())
    db.add(db_appt)
    try:
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Unable to create appointment: {exc}",
        ) from exc
    db.refresh(db_appt)
    return db_appt


def _get_appointment_or_404(db: Session, appointment_id: UUID, clinic_id: str) -> Appointment:
    appt = (
        db.query(Appointment)
        .filter(Appointment.id == appointment_id, Appointment.clinic_id == clinic_id)
        .first()
    )
    if not appt:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Appointment not found")
    return appt


@router.get("/{appointment_id}", response_model=AppointmentResponse)
def get_appointment(
    appointment_id: UUID, 
    token: dict = Depends(get_current_user_token), 
    db: Session = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    appt = _get_appointment_or_404(db, appointment_id, clinic_id)
    
    if user_type == "patient" and str(appt.patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access another patient's appointment")
        
    return appt


@router.patch("/{appointment_id}/cancel", response_model=AppointmentResponse)
def cancel_appointment(
    appointment_id: UUID, 
    token: dict = Depends(get_current_user_token), 
    db: Session = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    appt = _get_appointment_or_404(db, appointment_id, clinic_id)
    
    if user_type == "patient" and str(appt.patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot cancel another patient's appointment")
        
    appt.status = "cancelled"
    db.commit()
    db.refresh(appt)
    return appt


@router.patch("/{appointment_id}/approve", response_model=AppointmentResponse)
def approve_appointment(
    appointment_id: UUID, 
    token: dict = Depends(get_current_user_token), 
    db: Session = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    if user_type == "patient":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Patients cannot approve appointments")
        
    appt = _get_appointment_or_404(db, appointment_id, clinic_id)
    appt.status = "approved"
    db.commit()
    db.refresh(appt)
    return appt


@router.patch("/{appointment_id}/reject", response_model=AppointmentResponse)
def reject_appointment(
    appointment_id: UUID, 
    token: dict = Depends(get_current_user_token), 
    db: Session = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    if user_type == "patient":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Patients cannot reject appointments")
        
    appt = _get_appointment_or_404(db, appointment_id, clinic_id)
    appt.status = "rejected"
    db.commit()
    db.refresh(appt)
    return appt
