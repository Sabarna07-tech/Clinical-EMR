import re

path3 = "e:/clinic_emr/backend/api/tests/test_ai_router.py"
with open(path3, "r") as f:
    content3 = f.read()
    
# Fix indentation
content3 = content3.replace("assert response.status_code == 200\n            app.dependency_overrides.pop(get_current_user_token, None)", "        assert response.status_code == 200\n        app.dependency_overrides.pop(get_current_user_token, None)")

with open(path3, "w") as f:
    f.write(content3)

print("test_ai_router.py indentation fixed")
