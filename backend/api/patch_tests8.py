import re

path = "e:/clinic_emr/backend/api/src/security.py"
with open(path, "r") as f:
    content = f.read()

content = content.replace(".filter(ClinicStaff.id == staff_id, ClinicStaff.is_active.is_(True))", ".filter(ClinicStaff.id == (UUID(staff_id) if isinstance(staff_id, str) else staff_id), ClinicStaff.is_active.is_(True))")

content = content.replace(".filter(Patient.id == patient_id)", ".filter(Patient.id == (UUID(patient_id) if isinstance(patient_id, str) else patient_id))")

with open(path, "w") as f:
    f.write(content)
print("security.py UUID patched")
