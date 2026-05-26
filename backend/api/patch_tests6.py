import re

path = "e:/clinic_emr/backend/api/tests/test_ai_router.py"
with open(path, "r") as f:
    content = f.read()

# Replace the test client block completely to avoid any indentation or matching issues
new_client_block = """    with TestClient(app) as client:
        from src.security import create_access_token
        access_token = create_access_token({"sub": str(doctor.id), "sub_type": "staff", "clinic_id": clinic_id})
        
        response = client.post(
            "/v1/ai/generate-summary",
            json={"patient_id": patient_id, "clinic_id": clinic_id},
            headers={"Authorization": f"Bearer {access_token}"}
        )

        assert response.status_code == 200
        
    body = response.json()"""

content = re.sub(r'    with TestClient\(app\) as client:[\s\S]*?body = response\.json\(\)', new_client_block, content)

with open(path, "w") as f:
    f.write(content)
print("test_ai_router patched properly")
