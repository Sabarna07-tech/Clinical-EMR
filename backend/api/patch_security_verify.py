import os

path = "e:/clinic_emr/backend/api/src/security.py"
with open(path, "r") as f:
    content = f.read()

verify_func = """
def verify_patient_access(token: dict, requested_patient_id: str | UUID, requested_clinic_id: str | UUID):
    user_type = token.get("sub_type")
    token_sub = str(token.get("sub"))
    token_clinic = str(token.get("clinic_id"))
    
    if user_type == "patient":
        if token_sub != str(requested_patient_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access other patient's data")
    elif user_type == "staff":
        if token_clinic != str(requested_clinic_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access patients outside your clinic")
    else:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid token type")
"""

if "def verify_patient_access" not in content:
    content += "\n" + verify_func
    with open(path, "w") as f:
        f.write(content)
    print("security.py patched with verify_patient_access")
else:
    print("security.py already has verify_patient_access")
