"""Reports router — file upload/download with DB-backed metadata.

Files are stored to ``backend/api/uploads/reports/`` with UUID-based naming.
"""
from __future__ import annotations

import logging
import uuid as _uuid
from pathlib import Path
from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile, status
from fastapi.responses import FileResponse, StreamingResponse
from sqlalchemy.ext.asyncio import AsyncSession

from ..audit import log_audit
from ..database import get_db
from ..messaging import MessageChannel, get_whatsapp_sender
from ..models import ClinicStaff, Patient, ReportRecord
from ..notify import notify
from ..permissions import require_permission
from ..schemas import ReportResponse
from ..security import as_uuid, get_current_user_token, verify_patient_access
from ..sms import SmsSender, get_sms_sender
from ..storage import StorageBackend, get_storage
from sqlalchemy import select

logger = logging.getLogger(__name__)

router = APIRouter()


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
    current_user: ClinicStaff = Depends(require_permission("can_manage_lab_tests")),
    db: AsyncSession = Depends(get_db),
    storage: StorageBackend = Depends(get_storage),
    whatsapp_sender: MessageChannel = Depends(get_whatsapp_sender),
    sms_sender: SmsSender = Depends(get_sms_sender),
):
    """Upload a report file with metadata.

    Staff-only (``can_manage_lab_tests``; Doctors implicitly pass). The clinic is
    taken from the authenticated staff member, so uploads are clinic-isolated.
    Bytes go to the configured storage backend — never straight to ephemeral
    container disk in production.
    """
    actual_clinic_id = current_user.clinic_id

    patient = (await db.execute(select(Patient).filter(
        Patient.id == patient_id, Patient.clinic_id == actual_clinic_id
    ))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    MAX_SIZE = 10 * 1024 * 1024
    content = await file.read()
    if len(content) > MAX_SIZE:
        raise HTTPException(status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE, detail="File too large. Max 10MB allowed.")

    allowed_mimes = {"application/pdf", "image/jpeg", "image/png", "image/jpg"}
    if file.content_type not in allowed_mimes:
        raise HTTPException(status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE, detail="Unsupported file type.")

    # Store under a UUID key; the backend returns an opaque ref kept in file_path.
    ext = Path(file.filename or "report").suffix or ".bin"
    stored_name = f"{_uuid.uuid4().hex}{ext}"
    try:
        stored_ref = storage.save(stored_name, content, file.content_type)
    except Exception:
        # Never surface storage internals (paths/keys) to the caller or logs.
        logger.error("Report storage upload failed for patient %s", patient_id)
        raise HTTPException(status_code=500, detail="Storage upload failed")

    report = ReportRecord(
        clinic_id=actual_clinic_id,
        patient_id=patient_id,
        visit_id=visit_id,
        report_type=report_type,
        title=title or (file.filename or "Untitled Report"),
        file_path=stored_ref,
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

    await notify(
        db,
        event="report_ready",
        patient=patient,
        context={"report_type": report_type, "title": report.title},
        whatsapp_sender=whatsapp_sender,
        sms_sender=sms_sender,
    )

    await db.commit()
    await db.refresh(report)
    return report


@router.get("/", response_model=list[ReportResponse])
async def list_reports(
    clinic_id: UUID | None = Query(default=None),
    patient_id: Optional[UUID] = Query(default=None),
    report_type: Optional[str] = Query(default=None),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """List reports with optional filters."""
    actual_clinic_id = as_uuid(token.get("clinic_id"))
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
    verify_patient_access(token, patient_id or token.get("sub"), actual_clinic_id)
    patient_id = as_uuid(patient_id)

    query = (
        select(ReportRecord)
        .filter(ReportRecord.clinic_id == actual_clinic_id, ReportRecord.is_deleted.is_(False))
    )
    if patient_id:
        query = query.filter(ReportRecord.patient_id == patient_id)
    if report_type:
        query = query.filter(ReportRecord.report_type == report_type)
    query = query.order_by(ReportRecord.uploaded_at.desc(), ReportRecord.id.asc())
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()


@router.get("/{report_id}", response_model=ReportResponse)
async def get_report(
    report_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """Get a single report's metadata."""
    actual_clinic_id = as_uuid(token.get("clinic_id"))
    report = await _ensure_report_exists(db, report_id, actual_clinic_id)
    verify_patient_access(token, report.patient_id, actual_clinic_id)
    return report


@router.get("/{report_id}/download")
async def download_report(
    report_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
    storage: StorageBackend = Depends(get_storage),
):
    """Download the report file.

    Streams through the app behind the existing auth + clinic-isolation checks
    (no public/signed URLs). Local files use ``FileResponse`` unchanged; object
    storage is streamed so bytes never land on the container's local disk.
    """
    actual_clinic_id = as_uuid(token.get("clinic_id"))
    report = await _ensure_report_exists(db, report_id, actual_clinic_id)
    verify_patient_access(token, report.patient_id, actual_clinic_id)
    if not report.file_path:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Report file not found on server.",
        )

    filename = report.file_name or "report"
    media_type = report.mime_type or "application/octet-stream"

    local = storage.local_path(report.file_path)
    if local is not None:
        return FileResponse(path=local, filename=filename, media_type=media_type)

    try:
        data = storage.load(report.file_path)
    except Exception:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Report file not found on server.",
        )
    return StreamingResponse(
        iter([data]),
        media_type=media_type,
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


@router.delete("/{report_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_report(
    report_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_lab_tests")),
    db: AsyncSession = Depends(get_db),
    storage: StorageBackend = Depends(get_storage),
):
    """Soft-delete a report and best-effort remove its stored file."""
    actual_clinic_id = current_user.clinic_id
    report = await _ensure_report_exists(db, report_id, actual_clinic_id)
    report.is_deleted = True

    # Best-effort: reclaim the object; a storage failure must not block the
    # soft-delete (the row is the source of truth for access control).
    if report.file_path:
        try:
            storage.delete(report.file_path)
        except Exception:
            logger.warning("Best-effort storage delete failed for report %s", report.id)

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
