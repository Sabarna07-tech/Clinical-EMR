import re

path = "e:/clinic_emr/backend/api/tests/test_ai_router.py"
with open(path, "r") as f:
    content = f.read()

content = content.replace("json={\"patient_id\": patient_id, \"clinic_id\": clinic_id},\n            )", "json={\"patient_id\": patient_id, \"clinic_id\": clinic_id},\n                headers={\"X-Staff-Id\": str(doctor.id)}\n            )")
content = content.replace("from src.security import get_current_user_token", "")
content = content.replace("app.dependency_overrides[get_current_user_token] = lambda: {\"sub_type\": \"staff\", \"clinic_id\": clinic_id, \"sub\": str(doctor.id)}", "")
content = content.replace("app.dependency_overrides.pop(get_current_user_token, None)", "")

with open(path, "w") as f:
    f.write(content)
print("test_ai_router patched")
