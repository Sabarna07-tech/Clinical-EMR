"""Appointments router stub."""
from fastapi import APIRouter
from pydantic import BaseModel
from typing import Optional
from datetime import datetime

router = APIRouter()


class Appointment(BaseModel):
    id: Optional[int] = None
    patient_id: int
    doctor_id: Optional[int] = None
    scheduled_at: Optional[datetime] = None
    status: str = "pending"
    type: Optional[str] = None


@router.get("/")
async def list_appointments(date: Optional[str] = None, status: Optional[str] = None):
    return []


@router.post("/", status_code=201)
async def create_appointment(appt: Appointment):
    return {**appt.model_dump(), "id": 1}
