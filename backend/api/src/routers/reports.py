"""Reports router — file upload/download with DB-backed metadata.

Files are stored to ``backend/api/uploads/reports/`` with UUID-based naming.
"""
from __future__ import annotations

import os
import uuid as _uuid
from pathlib import Path
from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile, status
from fastapi.responses import FileResponse
from sqlalchemy.ext.asyncio import AsyncSession

from ..audit import log_audit
from ..database import get_db
from ..models import ClinicStaff, Patient, ReportRecord
from ..permissions import require_permission
from ..schemas import ReportResponse
from ..security import get_current_user_token, verify_patient_access
from sqlalchemy import select

SUPABASE_URL = os.getenv("SUPABASE_URL")
SUPABASE_KEY = os.getenv("SUPABASE_KEY")
supabase_client = None
if SUPABASE_URL and SUPABASE_KEY:
    from supabase import create_client
    supabase_client = create_client(SUPABASE_URL, SUPABASE_KEY)

router = APIRouter()

UPLOAD_DIR = Path(__file__).resolve().parents[2] / "uploads" / "reports"


async def _ensure_report_exists(db: AsyncSession, report_id: UUID, clinic_id: UUID) -> ReportRecord:
    report = (
        (await db.execute(select(ReportRecord)
        .filter(
            ReportRecord.id == report_id,
            ReportRecord.clinic_id == clinic_id,
            ReportRecord.is_deleted.is_(False),
        ))).scalars().first()
    )
    if not report:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Report not found")
    return report


@router.post("/", response_model=ReportResponse, status_code=status.HTTP_201_CREATED)
async def upload_report(
    patient_id: UUID = Form(...),
    clinic_id: UUID | None = Form(default=None),
    report_type: str = Form(default="general"),
    title: str = Form(default=""),
    visit_id: Optional[UUID] = Form(default=None),
    file: UploadFile = File(...),
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """Upload a report file with metadata."""
    actual_clinic_id = token.get("clinic_id")
    
    # If staff, check permission
    if token.get("sub_type") == "staff":
        staff = (await db.execute(select(ClinicStaff).filter(ClinicStaff.id == token.get("sub")))).scalars().first()
        if not staff or "can_manage_lab_tests" not in staff.role.permissions:
            raise HTTPException(status_code=403, detail="Not enough permissions")
            
    # Verify patient access for both staff and patients
    verify_patient_access(token, str(patient_id), actual_clinic_id)
    
    patient = (await db.execute(select(Patient).filter(Patient.id == patient_id, Patient.clinic_id == actual_clinic_id))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    MAX_SIZE = 10 * 1024 * 1024
    content = await file.read()
    if len(content) > MAX_SIZE:
        raise HTTPException(status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE, detail="File too large. Max 10MB allowed.")
    
    allowed_mimes = {"application/pdf", "image/jpeg", "image/png", "image/jpg"}
    if file.content_type not in allowed_mimes:
        raise HTTPException(status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE, detail="Unsupported file type.")
    
    # Ensure upload directory exists
    UPLOAD_DIR.mkdir(parents=True, exist_ok=True)

    # Generate unique filename
    ext = Path(file.filename or "report").suffix or ".bin"
    stored_name = f"{_uuid.uuid4().hex}{ext}"

    stored_path_str = ""
    if supabase_client:
        try:
            supabase_client.storage.from_("reports").upload(
                file=content,
                path=stored_name,
                file_options={"content-type": file.content_type}
            )
            stored_path_str = supabase_client.storage.from_("reports").get_public_url(stored_name)
        except Exception as e:
            raise HTTPException(status_code=500, detail=f"Storage upload failed: {str(e)}")
    else:
        UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
        stored_path = UPLOAD_DIR / stored_name
        stored_path.write_bytes(content)
        stored_path_str = str(stored_path)

    report = ReportRecord(
        clinic_id=actual_clinic_id,
        patient_id=patient_id,
        visit_id=visit_id,
        report_type=report_type,
        title=title or (file.filename or "Untitled Report"),
        file_path=stored_path_str,
        file_name=file.filename,
        file_size=len(content),
        mime_type=file.content_type,
        uploaded_by=current_user.id,
    )
    db.add(report)

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="upload_report",
        entity_type="report",
        entity_id=report.id,
        details={
            "patient_id": str(patient_id),
            "report_type": report_type,
            "file_name": file.filename,
            "file_size": len(content),
        },
    )
    await db.commit()
    await db.refresh(report)
    return report


@router.get("/", response_model=list[ReportResponse])
async def list_reports(
    clinic_id: UUID | None = Query(default=None),
    patient_id: Optional[UUID] = Query(default=None),
    report_type: Optional[str] = Query(default=None),
    skip: int = 0,
    limit: int = 50,
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """List reports with optional filters."""
    actual_clinic_id = token.get("clinic_id")
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
    verify_patient_access(token, patient_id or token.get("sub"), actual_clinic_id)
    
    query = (
        select(ReportRecord)
        .filter(ReportRecord.clinic_id == actual_clinic_id, ReportRecord.is_deleted.is_(False))
    )
    if patient_id:
        query = query.filter(ReportRecord.patient_id == patient_id)
    if report_type:
        query = query.filter(ReportRecord.report_type == report_type)
    return (await db.execute(query.order_by(ReportRecord.uploaded_at.desc()).offset(skip).limit(limit))).scalars().all()


@router.get("/{report_id}", response_model=ReportResponse)
async def get_report(
    report_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """Get a single report's metadata."""
    actual_clinic_id = token.get("clinic_id")
    report = await _ensure_report_exists(db, report_id, actual_clinic_id)
    verify_patient_access(token, report.patient_id, actual_clinic_id)
    return report


@router.get("/{report_id}/download")
async def download_report(
    report_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """Download the report file."""
    actual_clinic_id = token.get("clinic_id")
    report = await _ensure_report_exists(db, report_id, actual_clinic_id)
    verify_patient_access(token, report.patient_id, actual_clinic_id)
    if not report.file_path or not os.path.exists(report.file_path):
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Report file not found on server.",
        )
    return FileResponse(
        path=report.file_path,
        filename=report.file_name or "report",
        media_type=report.mime_type or "application/octet-stream",
    )


@router.delete("/{report_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_report(
    report_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_lab_tests")),
    db: AsyncSession = Depends(get_db),
):
    """Soft-delete a report (keeps file on disk)."""
    actual_clinic_id = current_user.clinic_id
    report = await _ensure_report_exists(db, report_id, actual_clinic_id)
    report.is_deleted = True

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="delete_report",
        entity_type="report",
        entity_id=report.id,
    )
    await db.commit()
    return None
