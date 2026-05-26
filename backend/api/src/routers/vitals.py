"""Vitals router with strict clinic isolation and JWT authorization."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import ClinicStaff, Patient, VitalSign
from ..schemas import VitalSignCreate, VitalSignResponse
from ..security import get_current_user_token

router = APIRouter()

def _get_context(token: dict) -> tuple[str, str, str]:
    return (
        token.get("sub_type"),
        str(token.get("sub")),
        str(token.get("clinic_id"))
    )

@router.post("/", response_model=VitalSignResponse, status_code=status.HTTP_201_CREATED)
def create_vital(
    vital: VitalSignCreate, 
    token: dict = Depends(get_current_user_token),
    db: Session = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    
    if str(vital.clinic_id) != clinic_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot log vitals outside your clinic")
        
    if user_type == "patient" and str(vital.patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot log vitals for another patient")
        
    if not db.query(Patient).filter(Patient.id == vital.patient_id, Patient.clinic_id == vital.clinic_id).first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    payload = vital.model_dump()
    
    # Override recorded_by based on context
    if user_type == "patient":
        # If a patient is logging their own vitals, recorded_by can just be their own ID or we leave it as None if schema allows.
        # But if schema requires UUID, we can just use the patient's ID to denote self-recorded.
        payload["recorded_by"] = UUID(user_id)
    else:
        # Staff is logging
        payload["recorded_by"] = UUID(user_id)
        if not db.query(ClinicStaff).filter(ClinicStaff.id == payload["recorded_by"], ClinicStaff.clinic_id == vital.clinic_id).first():
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Staff member not found")

    if payload.get("recorded_at") is None:
        payload.pop("recorded_at", None)

    db_vital = VitalSign(**payload)
    db.add(db_vital)
    db.commit()
    db.refresh(db_vital)
    return db_vital


@router.get("/", response_model=list[VitalSignResponse])
def list_vitals(
    patient_id: UUID, 
    token: dict = Depends(get_current_user_token),
    db: Session = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)
    
    if user_type == "patient" and str(patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot view vitals for another patient")
        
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
