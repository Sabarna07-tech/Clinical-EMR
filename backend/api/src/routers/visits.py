"""Visits router stub."""
from fastapi import APIRouter
from pydantic import BaseModel
from typing import Optional
from datetime import datetime

router = APIRouter()


class Visit(BaseModel):
    id: Optional[int] = None
    patient_id: int
    date: Optional[datetime] = None
    chief_complaint: Optional[str] = None
    diagnosis: Optional[str] = None
    notes: Optional[str] = None


@router.get("/")
async def list_visits():
    return []


@router.post("/", status_code=201)
async def create_visit(visit: Visit):
    return {**visit.model_dump(), "id": 1}
