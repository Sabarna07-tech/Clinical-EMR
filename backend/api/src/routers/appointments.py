"""Appointments router with strict clinic isolation."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import Appointment, ClinicStaff, Patient
from ..schemas import AppointmentCreate, AppointmentResponse

router = APIRouter()


@router.get("/", response_model=list[AppointmentResponse])
def list_appointments(
    clinic_id: UUID = Query(...),
    appointment_date: str | None = None,
    patient_id: UUID | None = None,
    doctor_id: UUID | None = None,
    status_filter: str | None = Query(default=None, alias="status"),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
):
    query = db.query(Appointment).filter(Appointment.clinic_id == clinic_id)
    if appointment_date:
        query = query.filter(Appointment.appointment_date == appointment_date)
    if patient_id is not None:
        query = query.filter(Appointment.patient_id == patient_id)
    if doctor_id is not None:
        query = query.filter(Appointment.doctor_id == doctor_id)
    if status_filter:
        query = query.filter(Appointment.status == status_filter)
    return query.offset(skip).limit(limit).all()


@router.post("/", response_model=AppointmentResponse, status_code=status.HTTP_201_CREATED)
def create_appointment(appt: AppointmentCreate, db: Session = Depends(get_db)):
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


@router.get("/{appointment_id}", response_model=AppointmentResponse)
def get_appointment(appointment_id: UUID, clinic_id: UUID = Query(...), db: Session = Depends(get_db)):
    appt = (
        db.query(Appointment)
        .filter(Appointment.id == appointment_id, Appointment.clinic_id == clinic_id)
        .first()
    )
    if not appt:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Appointment not found")
    return appt


@router.patch("/{appointment_id}/cancel", response_model=AppointmentResponse)
def cancel_appointment(appointment_id: UUID, clinic_id: UUID = Query(...), db: Session = Depends(get_db)):
    appt = (
        db.query(Appointment)
        .filter(Appointment.id == appointment_id, Appointment.clinic_id == clinic_id)
        .first()
    )
    if not appt:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Appointment not found")
    appt.status = "cancelled"
    db.commit()
    db.refresh(appt)
    return appt


@router.patch("/{appointment_id}/approve", response_model=AppointmentResponse)
def approve_appointment(appointment_id: UUID, clinic_id: UUID = Query(...), db: Session = Depends(get_db)):
    appt = (
        db.query(Appointment)
        .filter(Appointment.id == appointment_id, Appointment.clinic_id == clinic_id)
        .first()
    )
    if not appt:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Appointment not found")
    appt.status = "approved"
    db.commit()
    db.refresh(appt)
    return appt


@router.patch("/{appointment_id}/reject", response_model=AppointmentResponse)
def reject_appointment(appointment_id: UUID, clinic_id: UUID = Query(...), db: Session = Depends(get_db)):
    appt = (
        db.query(Appointment)
        .filter(Appointment.id == appointment_id, Appointment.clinic_id == clinic_id)
        .first()
    )
    if not appt:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Appointment not found")
    appt.status = "rejected"
    db.commit()
    db.refresh(appt)
    return appt
