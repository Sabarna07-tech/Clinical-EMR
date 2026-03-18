"""Prescriptions router placeholder with strict clinic scoping."""
from __future__ import annotations

from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Query, status
from pydantic import BaseModel

router = APIRouter()


class MedicineItem(BaseModel):
    name: str
    dosage: Optional[str] = None
    frequency: Optional[str] = None
    duration: Optional[str] = None


class PrescriptionPayload(BaseModel):
    clinic_id: UUID
    visit_id: UUID
    patient_id: UUID
    medicines: list[MedicineItem] = []
    instructions: Optional[str] = None


@router.get("/")
def list_prescriptions(clinic_id: UUID = Query(...), patient_id: UUID = Query(...)):
    return {"clinic_id": str(clinic_id), "patient_id": str(patient_id), "items": []}


@router.post("/", status_code=status.HTTP_201_CREATED)
async def create_prescription(rx: PrescriptionPayload):
    return {**rx.model_dump(mode="json"), "id": "00000000-0000-0000-0000-000000000001"}
