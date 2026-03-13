"""Patients router stub."""
from fastapi import APIRouter
from pydantic import BaseModel
from typing import Optional

router = APIRouter()


class Patient(BaseModel):
    id: Optional[int] = None
    name: str
    age: int
    gender: Optional[str] = None
    phone: Optional[str] = None


@router.get("/")
async def list_patients(search: str = "", page: int = 1, page_size: int = 20):
    # TODO: query PostgreSQL
    return {"items": [], "total": 0}


@router.post("/", status_code=201)
async def create_patient(patient: Patient):
    # TODO: insert into DB
    return {**patient.model_dump(), "id": 1}


@router.get("/{patient_id}")
async def get_patient(patient_id: int):
    # TODO: fetch from DB
    return {"id": patient_id, "name": "Stub Patient"}


@router.get("/{patient_id}/visits")
async def list_patient_visits(patient_id: int):
    return []


@router.get("/{patient_id}/prescriptions")
async def list_patient_prescriptions(patient_id: int):
    return []
