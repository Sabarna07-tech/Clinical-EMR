"""Reports router placeholder with strict clinic scoping."""
from __future__ import annotations

from typing import Optional
from uuid import UUID

from fastapi import APIRouter, File, Form, UploadFile, Query, status

router = APIRouter()


@router.get("/")
async def list_reports(clinic_id: UUID = Query(...), patient_id: Optional[UUID] = Query(default=None)):
    return {"clinic_id": str(clinic_id), "patient_id": str(patient_id) if patient_id else None, "items": []}


@router.post("/", status_code=status.HTTP_201_CREATED)
async def upload_report(
    clinic_id: UUID = Form(...),
    patient_id: UUID = Form(...),
    report_type: str = Form(default=""),
    file: UploadFile = File(...),
):
    return {
        "id": "00000000-0000-0000-0000-000000000001",
        "clinic_id": str(clinic_id),
        "patient_id": str(patient_id),
        "report_type": report_type,
        "file_url": f"stub://{file.filename}",
    }
