import re

path = "e:/clinic_emr/backend/api/src/routers/auth.py"
with open(path, "r") as f:
    content = f.read()

new_imports = """from datetime import datetime, timedelta, timezone
import secrets
from pydantic import BaseModel
from ..models import OtpSession, TokenBlacklist
from ..security import create_access_token, create_refresh_token, pwd_context, get_current_user_token
"""

if "from pydantic import BaseModel" not in content:
    content = content.replace("from uuid import UUID\n", "from uuid import UUID\n" + new_imports)

with open(path, "w") as f:
    f.write(content)
print("auth.py imports patched properly")
