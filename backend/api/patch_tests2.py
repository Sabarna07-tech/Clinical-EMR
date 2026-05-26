import re

path1 = "e:/clinic_emr/backend/api/tests/test_auth_api.py"
with open(path1, "r") as f:
    content1 = f.read()

# Fix dev_otp hardcoding in test_doctor_register_and_login_flow_returns_expected_json_structure
content1 = content1.replace(
    'assert request_otp_response.json() == {\n            "message": "OTP sent",\n            "dev_otp": "123456",\n        }',
    'assert request_otp_response.json()["message"] == "OTP sent"\n        dynamic_otp = request_otp_response.json()["dev_otp"]'
)
content1 = content1.replace(
    'json={"phone": "7777777777", "otp": "123456"},',
    'json={"phone": "7777777777", "otp": dynamic_otp},'
)

# Fix dev_otp hardcoding in test_patient_request_otp_and_verify_flow_autocreates_patient_for_testing
content1 = content1.replace(
    'assert request_body["dev_otp"] == "123456"',
    'dynamic_pat_otp = request_body["dev_otp"]'
)
content1 = content1.replace(
    'json={"phone": phone, "otp": "123456", "clinic_id": request_body["clinic_id"]},',
    'json={"phone": phone, "otp": dynamic_pat_otp, "clinic_id": request_body["clinic_id"]},'
)

with open(path1, "w") as f:
    f.write(content1)

print("test_auth_api patched for dynamic otp")
