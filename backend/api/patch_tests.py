import re

# 1. test_auth_api.py
path1 = "e:/clinic_emr/backend/api/tests/test_auth_api.py"
with open(path1, "r") as f:
    content1 = f.read()

content1 = content1.replace('"can_manage_branch_admin",', '"can_manage_branch_admin",\n            "access_token",\n            "refresh_token",')

with open(path1, "w") as f:
    f.write(content1)

# 2. test_e2e_doctor_flow.py
path2 = "e:/clinic_emr/backend/api/tests/test_e2e_doctor_flow.py"
with open(path2, "r") as f:
    content2 = f.read()

content2 = content2.replace('"can_manage_branch_admin",', '"can_manage_branch_admin",\n            "access_token",\n            "refresh_token",')

with open(path2, "w") as f:
    f.write(content2)

# 3. test_ai_router.py
path3 = "e:/clinic_emr/backend/api/tests/test_ai_router.py"
with open(path3, "r") as f:
    content3 = f.read()
    
# We will override get_current_user_token to return a dummy token in the test client
ai_patch = """        with TestClient(app) as client:
            # We override get_current_user_token to bypass 401
            from src.security import get_current_user_token
            app.dependency_overrides[get_current_user_token] = lambda: {"sub_type": "staff", "clinic_id": clinic_id, "sub": str(doctor.id)}
            
            response = client.post(
                "/v1/ai/generate-summary","""
content3 = content3.replace("""        with TestClient(app) as client:
            response = client.post(
                "/v1/ai/generate-summary",""", ai_patch)
content3 = content3.replace("assert response.status_code == 200", "assert response.status_code == 200\n            app.dependency_overrides.pop(get_current_user_token, None)")

with open(path3, "w") as f:
    f.write(content3)

print("Tests patched")
