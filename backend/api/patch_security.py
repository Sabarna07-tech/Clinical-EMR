import os
import re

path = "e:/clinic_emr/backend/api/src/security.py"
with open(path, "r") as f:
    content = f.read()

# Update JWT_SECRET and add passlib / bcrypt
new_imports = """import os
import secrets
import datetime
import jwt
from uuid import UUID
from fastapi import Request, Depends, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.orm import Session
from slowapi import Limiter
from slowapi.util import get_remote_address
from passlib.context import CryptContext

from .database import get_db
from .models import ClinicStaff, Patient, TokenBlacklist

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

SECRET_KEY = os.getenv("JWT_SECRET") or secrets.token_urlsafe(32)
ALGORITHM = "HS256"
ACCESS_TOKEN_EXPIRE_MINUTES = 15
REFRESH_TOKEN_EXPIRE_DAYS = 7"""

content = re.sub(r"import os[\s\S]*?ACCESS_TOKEN_EXPIRE_MINUTES = 60 \* 24 \* 7 # 1 week", new_imports, content)

# Add create_refresh_token, verify_token, etc.
token_funcs = """def create_access_token(data: dict, expires_delta: datetime.timedelta | None = None) -> str:
    to_encode = data.copy()
    if expires_delta:
        expire = datetime.datetime.now(datetime.timezone.utc) + expires_delta
    else:
        expire = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    to_encode.update({"exp": expire, "jti": secrets.token_hex(16), "type": "access"})
    return jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)

def create_refresh_token(data: dict) -> str:
    to_encode = data.copy()
    expire = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=REFRESH_TOKEN_EXPIRE_DAYS)
    to_encode.update({"exp": expire, "jti": secrets.token_hex(16), "type": "refresh"})
    return jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)

def is_token_blacklisted(jti: str, db: Session) -> bool:
    return db.query(TokenBlacklist).filter(TokenBlacklist.jti == jti).first() is not None

def decode_access_token(token: str, db: Session = None) -> dict:
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        if db and is_token_blacklisted(payload.get("jti"), db):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token has been revoked")
        return payload
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token has expired")
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid token")"""

content = re.sub(r"def create_access_token[\s\S]*?def get_current_user_token", token_funcs + "\n\ndef get_current_user_token", content)

# Update get_current_user_token and others to pass db to decode
content = content.replace("def get_current_user_token(\n    credentials: HTTPAuthorizationCredentials = Depends(security)\n) -> dict:\n    return decode_access_token(credentials.credentials)", 
"""def get_current_user_token(
    credentials: HTTPAuthorizationCredentials = Depends(security),
    db: Session = Depends(get_db)
) -> dict:
    return decode_access_token(credentials.credentials, db)""")

content = content.replace("payload = decode_access_token(credentials.credentials)", "payload = decode_access_token(credentials.credentials, db)")

with open(path, "w") as f:
    f.write(content)

print("security.py patched")
