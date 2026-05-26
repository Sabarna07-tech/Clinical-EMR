import re

# 1. auth.py
path1 = "e:/clinic_emr/backend/api/src/routers/auth.py"
with open(path1, "r") as f:
    content1 = f.read()

content1 = content1.replace("datetime.now(timezone.utc)", "datetime.utcnow()")
with open(path1, "w") as f:
    f.write(content1)

# 2. test_e2e_doctor_flow.py
path2 = "e:/clinic_emr/backend/api/tests/test_e2e_doctor_flow.py"
with open(path2, "r") as f:
    content2 = f.read()

content2 = content2.replace(
    'assert request_otp_response.json() == {\n            "message": "OTP sent",\n            "dev_otp": "123456",\n        }',
    'assert request_otp_response.json()["message"] == "OTP sent"\n        dynamic_otp = request_otp_response.json()["dev_otp"]'
)
content2 = content2.replace(
    'json={"phone": random_phone, "otp": "123456"},',
    'json={"phone": random_phone, "otp": dynamic_otp},'
)

with open(path2, "w") as f:
    f.write(content2)

# 3. test_ai_router.py offset naive
path3 = "e:/clinic_emr/backend/api/tests/test_ai_router.py"
with open(path3, "r") as f:
    content3 = f.read()
    
with open(path3, "w") as f:
    f.write(content3)

print("Final test patches applied")
