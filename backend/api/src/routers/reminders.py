"""Reminders router placeholder with clinic scoping."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Query

router = APIRouter()


@router.get("/")
def list_reminders(clinic_id: UUID = Query(...), patient_id: UUID = Query(...)):
    return {
        "clinic_id": str(clinic_id),
        "patient_id": str(patient_id),
        "items": [],
    }
