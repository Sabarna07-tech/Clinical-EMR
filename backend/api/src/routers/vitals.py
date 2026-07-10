"""Vitals router with strict clinic isolation and JWT authorization."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import ClinicStaff, Patient, VitalSign
from ..schemas import VitalSignCreate, VitalSignResponse
from ..security import as_uuid, get_current_user_token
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

@router.post("/", response_model=VitalSignResponse, status_code=status.HTTP_201_CREATED)
async def create_vital(
    vital: VitalSignCreate,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)

    if vital.clinic_id != clinic_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot log vitals outside your clinic")
        
    if user_type == "patient" and str(vital.patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot log vitals for another patient")
        
    if not (await db.execute(select(Patient).filter(Patient.id == vital.patient_id, Patient.clinic_id == vital.clinic_id))).scalars().first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    payload = vital.model_dump()
    
    # Override recorded_by based on context
    if user_type == "patient":
        # If a patient is logging their own vitals, recorded_by can just be their own ID or we leave it as None if schema allows.
        # But if schema requires UUID, we can just use the patient's ID to denote self-recorded.
        payload["recorded_by"] = as_uuid(user_id)
    else:
        # Staff is logging
        payload["recorded_by"] = as_uuid(user_id)
        if not (await db.execute(select(ClinicStaff).filter(ClinicStaff.id == payload["recorded_by"], ClinicStaff.clinic_id == vital.clinic_id))).scalars().first():
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Staff member not found")

    if payload.get("recorded_at") is None:
        payload.pop("recorded_at", None)

    db_vital = VitalSign(**payload)
    db.add(db_vital)
    await db.commit()
    await db.refresh(db_vital)
    return db_vital


@router.get("/", response_model=list[VitalSignResponse])
async def list_vitals(
    patient_id: UUID,
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db)
):
    user_type, user_id, clinic_id = _get_context(token)

    if user_type == "patient" and str(patient_id) != user_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot view vitals for another patient")

    patient = (
        (await db.execute(select(Patient)
        .filter(Patient.id == patient_id, Patient.clinic_id == clinic_id))).scalars().first()
    )
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    vitals = (
        (await db.execute(select(VitalSign)
        .filter(VitalSign.clinic_id == clinic_id, VitalSign.patient_id == patient_id)
        .order_by(VitalSign.recorded_at.desc(), VitalSign.id.asc())
        .offset(skip)
        .limit(limit))).scalars().all()
    )
    return vitals
