import re

path = "e:/clinic_emr/backend/api/tests/test_ai_router.py"
with open(path, "r") as f:
    content = f.read()

content = content.replace("patient_id = str(patient.id)\n        clinic_id = str(clinic.id)\n    finally:", "patient_id = str(patient.id)\n        clinic_id = str(clinic.id)\n        doctor_id = str(doctor.id)\n    finally:")

content = content.replace('access_token = create_access_token({"sub": str(doctor.id), "sub_type": "staff", "clinic_id": clinic_id})', 'access_token = create_access_token({"sub": doctor_id, "sub_type": "staff", "clinic_id": clinic_id})')

with open(path, "w") as f:
    f.write(content)
print("test_ai_router patched doctor_id")
