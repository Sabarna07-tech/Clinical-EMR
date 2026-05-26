import re

path = "e:/clinic_emr/backend/api/src/routers/reports.py"
with open(path, "r") as f:
    content = f.read()

# Add imports
if "verify_patient_access" not in content:
    content = content.replace("from ..schemas import ReportResponse", "from ..schemas import ReportResponse\nfrom ..security import get_current_user_token, verify_patient_access")

# Patch upload_report for file validation
old_upload_start = """    # Ensure upload directory exists
    UPLOAD_DIR.mkdir(parents=True, exist_ok=True)"""

new_upload_start = """    MAX_SIZE = 10 * 1024 * 1024
    content = await file.read()
    if len(content) > MAX_SIZE:
        raise HTTPException(status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE, detail="File too large. Max 10MB allowed.")
    
    allowed_mimes = {"application/pdf", "image/jpeg", "image/png", "image/jpg"}
    if file.content_type not in allowed_mimes:
        raise HTTPException(status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE, detail="Unsupported file type.")
    
    # Ensure upload directory exists
    UPLOAD_DIR.mkdir(parents=True, exist_ok=True)"""

content = content.replace(old_upload_start, new_upload_start)
content = content.replace("    content = await file.read()\n    stored_path.write_bytes(content)", "    stored_path.write_bytes(content)")

# Patch list_reports
old_list = """def list_reports(
    clinic_id: UUID = Query(...),
    patient_id: Optional[UUID] = Query(default=None),
    report_type: Optional[str] = Query(default=None),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
):
    \"\"\"List reports with optional filters.\"\"\"
    query = (
        db.query(ReportRecord)
        .filter(ReportRecord.clinic_id == clinic_id, ReportRecord.is_deleted.is_(False))
    )"""

new_list = """def list_reports(
    clinic_id: UUID = Query(...),
    patient_id: Optional[UUID] = Query(default=None),
    report_type: Optional[str] = Query(default=None),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    \"\"\"List reports with optional filters.\"\"\"
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
        clinic_id = token.get("clinic_id")
    verify_patient_access(token, patient_id or token.get("sub"), clinic_id)
    
    query = (
        db.query(ReportRecord)
        .filter(ReportRecord.clinic_id == clinic_id, ReportRecord.is_deleted.is_(False))
    )"""

content = content.replace(old_list, new_list)

# Patch get_report
old_get = """def get_report(
    report_id: UUID,
    clinic_id: UUID = Query(...),
    db: Session = Depends(get_db),
):
    \"\"\"Get a single report's metadata.\"\"\"
    return _ensure_report_exists(db, report_id, clinic_id)"""

new_get = """def get_report(
    report_id: UUID,
    clinic_id: UUID = Query(...),
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    \"\"\"Get a single report's metadata.\"\"\"
    if token.get("sub_type") == "patient":
        clinic_id = token.get("clinic_id")
    report = _ensure_report_exists(db, report_id, clinic_id)
    verify_patient_access(token, report.patient_id, clinic_id)
    return report"""

content = content.replace(old_get, new_get)

# Patch download_report
old_download = """def download_report(
    report_id: UUID,
    clinic_id: UUID = Query(...),
    db: Session = Depends(get_db),
):
    \"\"\"Download the report file.\"\"\"
    report = _ensure_report_exists(db, report_id, clinic_id)"""

new_download = """def download_report(
    report_id: UUID,
    clinic_id: UUID = Query(...),
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    \"\"\"Download the report file.\"\"\"
    if token.get("sub_type") == "patient":
        clinic_id = token.get("clinic_id")
    report = _ensure_report_exists(db, report_id, clinic_id)
    verify_patient_access(token, report.patient_id, clinic_id)"""

content = content.replace(old_download, new_download)

with open(path, "w") as f:
    f.write(content)
print("reports.py patched")
