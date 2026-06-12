"""Security utilities, JWT handling, and Rate Limiting setup."""
import os
import secrets
import datetime
import jwt
from uuid import UUID
from fastapi import Request, Depends, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.ext.asyncio import AsyncSession
from slowapi import Limiter
from slowapi.util import get_remote_address
from passlib.context import CryptContext

from .database import get_db
from .models import ClinicStaff, Patient, TokenBlacklist, RefreshToken

pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

SECRET_KEY = os.getenv("JWT_SECRET")
if not SECRET_KEY:
    if os.getenv("ENV") == "production":
        raise ValueError("JWT_SECRET must be set in production")
    SECRET_KEY = secrets.token_urlsafe(32)
ALGORITHM = "HS256"
ACCESS_TOKEN_EXPIRE_MINUTES = 15
REFRESH_TOKEN_EXPIRE_DAYS = 7

# Initialize rate limiter. A generous global default applies to every route
# via SlowAPIMiddleware; sensitive endpoints add stricter per-route limits.
limiter = Limiter(
    key_func=get_remote_address,
    default_limits=[os.getenv("RATE_LIMIT_DEFAULT", "1000/minute")],
)

security = HTTPBearer()

def create_access_token(data: dict, expires_delta: datetime.timedelta | None = None) -> str:
    to_encode = data.copy()
    if expires_delta:
        expire = datetime.datetime.now(datetime.timezone.utc) + expires_delta
    else:
        expire = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    to_encode.update({"exp": expire, "jti": secrets.token_hex(16), "type": "access"})
    return jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)

import hashlib
from sqlalchemy import select
async def create_refresh_token(data: dict, db: AsyncSession) -> str:
    to_encode = data.copy()
    expire = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=REFRESH_TOKEN_EXPIRE_DAYS)
    to_encode.update({"exp": expire, "jti": secrets.token_hex(16), "type": "refresh"})
    token = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    
    token_hash = hashlib.sha256(token.encode()).hexdigest()
    user_id_str = data.get("sub")
    rt = RefreshToken(
        user_id=UUID(user_id_str) if isinstance(user_id_str, str) else user_id_str,
        user_type=data.get("sub_type"),
        token_hash=token_hash,
        expires_at=expire
    )
    db.add(rt)
    await db.commit()
    return token

async def is_token_blacklisted(jti: str, db: AsyncSession) -> bool:
    return (await db.execute(select(TokenBlacklist).filter(TokenBlacklist.jti == jti))).scalars().first() is not None

async def decode_access_token(token: str, db: AsyncSession = None) -> dict:
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        if db and await is_token_blacklisted(payload.get("jti"), db):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token has been revoked")
        return payload
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token has expired")
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid token")

async def get_current_user_token(
    credentials: HTTPAuthorizationCredentials = Depends(security),
    db: AsyncSession = Depends(get_db)
) -> dict:
    return await decode_access_token(credentials.credentials, db)

async def get_current_staff_user(
    credentials: HTTPAuthorizationCredentials = Depends(security),
    db: AsyncSession = Depends(get_db),
) -> ClinicStaff:
    payload = await decode_access_token(credentials.credentials, db)
    user_type = payload.get("sub_type")
    
    if user_type != "staff":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Requires staff token",
        )
        
    staff_id = payload.get("sub")
    if staff_id is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token payload invalid",
        )
        
    staff_member = (
        (await db.execute(select(ClinicStaff)
        .filter(ClinicStaff.id == (UUID(staff_id) if isinstance(staff_id, str) else staff_id), ClinicStaff.is_active.is_(True)))).scalars().first()
    )
    if not staff_member:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authenticated staff session is invalid or inactive.",
        )
    return staff_member

async def get_current_patient_user(
    credentials: HTTPAuthorizationCredentials = Depends(security),
    db: AsyncSession = Depends(get_db),
) -> Patient:
    payload = await decode_access_token(credentials.credentials, db)
    user_type = payload.get("sub_type")
    
    if user_type != "patient":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Requires patient token",
        )
        
    patient_id = payload.get("sub")
    if patient_id is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token payload invalid",
        )
        
    patient = (
        (await db.execute(select(Patient)
        .filter(Patient.id == (UUID(patient_id) if isinstance(patient_id, str) else patient_id)))).scalars().first()
    )
    if not patient:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authenticated patient session is invalid.",
        )
    return patient

def require_doctor_user(
    current_user: ClinicStaff = Depends(get_current_staff_user),
) -> ClinicStaff:
    if current_user.role != "Doctor":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only doctors can access this resource.",
        )
    return current_user


def verify_patient_access(token: dict, requested_patient_id: str | UUID | None, requested_clinic_id: str | UUID | None):
    user_type = token.get("sub_type")
    token_sub = str(token.get("sub"))
    token_clinic = str(token.get("clinic_id"))
    
    if user_type == "patient":
        if requested_patient_id is not None and token_sub != str(requested_patient_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access other patient's data")
    elif user_type == "staff":
        if requested_clinic_id is not None and token_clinic != str(requested_clinic_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access patients outside your clinic")
    else:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid token type")
