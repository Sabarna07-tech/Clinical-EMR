"""Reports router stub."""
from fastapi import APIRouter, UploadFile, File, Form
from pydantic import BaseModel
from typing import Optional

router = APIRouter()


class Report(BaseModel):
    id: Optional[int] = None
    patient_id: int
    visit_id: Optional[int] = None
    report_type: Optional[str] = None
    file_url: Optional[str] = None


@router.get("/")
async def list_reports():
    return []


@router.post("/", status_code=201)
async def upload_report(
    file: UploadFile = File(...),
    patient_id: int = Form(...),
    report_type: str = Form(default=""),
):
    # TODO: save file to object storage (GCS/S3), store metadata in DB
    return {"id": 1, "patient_id": patient_id, "report_type": report_type, "file_url": "stub://"}
