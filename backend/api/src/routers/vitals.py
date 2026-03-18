"""Vitals router with strict clinic isolation."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import ClinicStaff, Patient, VitalSign
from ..schemas import VitalSignCreate, VitalSignResponse

router = APIRouter()


@router.post("/", response_model=VitalSignResponse, status_code=status.HTTP_201_CREATED)
def create_vital(vital: VitalSignCreate, db: Session = Depends(get_db)):
    if not db.query(Patient).filter(Patient.id == vital.patient_id, Patient.clinic_id == vital.clinic_id).first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    if not db.query(ClinicStaff).filter(ClinicStaff.id == vital.recorded_by, ClinicStaff.clinic_id == vital.clinic_id).first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Staff member not found")

    payload = vital.model_dump()
    if payload.get("recorded_at") is None:
        payload.pop("recorded_at", None)

    db_vital = VitalSign(**payload)
    db.add(db_vital)
    db.commit()
    db.refresh(db_vital)
    return db_vital


@router.get("/", response_model=list[VitalSignResponse])
def list_vitals(clinic_id: UUID = Query(...), patient_id: UUID = Query(...), db: Session = Depends(get_db)):
    patient = (
        db.query(Patient)
        .filter(Patient.id == patient_id, Patient.clinic_id == clinic_id)
        .first()
    )
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    vitals = (
        db.query(VitalSign)
        .filter(VitalSign.clinic_id == clinic_id, VitalSign.patient_id == patient_id)
        .order_by(VitalSign.recorded_at.desc())
        .all()
    )
    return vitals
