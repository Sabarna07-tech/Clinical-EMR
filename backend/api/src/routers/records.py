"""Medical records router with strict clinic isolation."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import MedicalRecord
from ..schemas import MedicalRecordResponse

router = APIRouter()


@router.get("/", response_model=list[MedicalRecordResponse])
def list_records(clinic_id: UUID = Query(...), patient_id: UUID = Query(...), db: Session = Depends(get_db)):
    records = (
        db.query(MedicalRecord)
        .filter(MedicalRecord.clinic_id == clinic_id, MedicalRecord.patient_id == patient_id)
        .order_by(MedicalRecord.upload_date.desc())
        .all()
    )
    return records
