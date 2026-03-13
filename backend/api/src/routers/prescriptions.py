"""Prescriptions router stub."""
from fastapi import APIRouter
from pydantic import BaseModel
from typing import Optional, List

router = APIRouter()


class MedicineItem(BaseModel):
    name: str
    dosage: Optional[str] = None
    frequency: Optional[str] = None
    duration: Optional[str] = None


class Prescription(BaseModel):
    id: Optional[int] = None
    visit_id: int
    patient_id: int
    medicines: List[MedicineItem] = []
    instructions: Optional[str] = None


@router.post("/", status_code=201)
async def create_prescription(rx: Prescription):
    return {**rx.model_dump(), "id": 1}
