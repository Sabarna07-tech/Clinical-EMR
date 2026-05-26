import re

path = "e:/clinic_emr/backend/api/src/routers/visits.py"
with open(path, "r") as f:
    content = f.read()

# Add imports
if "verify_patient_access" not in content:
    content = content.replace(
        "from ..schemas import VisitCreate, VisitResponse",
        "from ..schemas import VisitCreate, VisitResponse\nfrom ..security import get_current_user_token, verify_patient_access"
    )

# update create_visit
new_create_visit = """def create_visit(visit_input: VisitCreate, db: Session = Depends(get_db), token: dict = Depends(get_current_user_token)):
    verify_patient_access(token, visit_input.patient_id, visit_input.clinic_id)
    patient = (
"""
content = re.sub(r"def create_visit\(visit_input: VisitCreate, db: Session = Depends\(get_db\)\):\n    patient = \(", new_create_visit, content)

# update list_patient_visits
new_list = """def list_patient_visits(patient_id: UUID, clinic_id: UUID = Query(...), db: Session = Depends(get_db), token: dict = Depends(get_current_user_token)):
    verify_patient_access(token, patient_id, clinic_id)
    patient = ("""
content = re.sub(r"def list_patient_visits\(patient_id: UUID, clinic_id: UUID = Query\(\.\.\.\), db: Session = Depends\(get_db\)\):\n    patient = \(", new_list, content)

# update list_current_patient_visits
new_current = """def list_current_patient_visits(
    clinic_id: UUID = Query(...),
    patient_id: UUID | None = Query(default=None),
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token)
):
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
        clinic_id = token.get("clinic_id")
    
    verify_patient_access(token, patient_id, clinic_id)"""
content = re.sub(r"def list_current_patient_visits\([\s\S]*?\):\n    if patient_id is None:", new_current + "\n    if patient_id is None:", content)

with open(path, "w") as f:
    f.write(content)
print("visits.py patched")
