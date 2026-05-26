import re

path = "e:/clinic_emr/backend/api/src/routers/reminders.py"
with open(path, "r") as f:
    content = f.read()

# Add verify_patient_access
if "verify_patient_access" not in content:
    content = content.replace("from ..schemas import ReminderCreate, ReminderResponse", "from ..schemas import ReminderCreate, ReminderResponse\nfrom ..security import get_current_user_token, verify_patient_access")

# Patch list_reminders
old_list = """def list_reminders(
    clinic_id: UUID = Query(...),
    patient_id: Optional[UUID] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    reminder_type: Optional[str] = Query(default=None),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
):
    \"\"\"List reminders with optional filters.\"\"\"
    query = db.query(ReminderModel).filter(ReminderModel.clinic_id == clinic_id)"""

new_list = """def list_reminders(
    clinic_id: UUID = Query(...),
    patient_id: Optional[UUID] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    reminder_type: Optional[str] = Query(default=None),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    \"\"\"List reminders with optional filters.\"\"\"
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
        clinic_id = token.get("clinic_id")
    verify_patient_access(token, patient_id or token.get("sub"), clinic_id)
    query = db.query(ReminderModel).filter(ReminderModel.clinic_id == clinic_id)"""

content = content.replace(old_list, new_list)

with open(path, "w") as f:
    f.write(content)
print("reminders.py patched")
