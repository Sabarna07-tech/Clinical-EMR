"""Medical records router with strict clinic isolation."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import MedicalRecord
from ..schemas import MedicalRecordResponse
from ..security import get_current_user_token, verify_patient_access
from sqlalchemy import select

router = APIRouter()


@router.get("/", response_model=list[MedicalRecordResponse])
async def list_records(
    clinic_id: UUID | None = Query(default=None),
    patient_id: UUID | None = Query(default=None),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token)
):
    actual_clinic_id = token.get("clinic_id")
    if token.get("sub_type") == "patient":
        # Force the patient_id to be the token's subject for patients
        patient_id = token.get("sub")
    
    if not patient_id:
        from fastapi import HTTPException, status
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="patient_id is required")

    verify_patient_access(token, patient_id, actual_clinic_id)
    # Convert string UUIDs to UUID objects for SQLAlchemy filtering
    if isinstance(actual_clinic_id, str):
        actual_clinic_id = UUID(actual_clinic_id)
    if isinstance(patient_id, str):
        patient_id = UUID(patient_id)
        
    records = (
        (await db.execute(select(MedicalRecord)
        .filter(MedicalRecord.clinic_id == actual_clinic_id, MedicalRecord.patient_id == patient_id)
        .order_by(MedicalRecord.upload_date.desc(), MedicalRecord.id.asc())
        .offset(skip)
        .limit(limit))).scalars().all()
    )
    return records
