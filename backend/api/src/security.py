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
# Short-lived token proving a phone was just OTP-verified. Authorizes ONLY the
# completion of patient registration for that exact phone — never a session.
REGISTRATION_TOKEN_EXPIRE_MINUTES = 10
REGISTRATION_TOKEN_SCOPE = "patient_registration"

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

def create_registration_token(phone: str) -> str:
    """Issue a scoped token that authorizes ONLY completing patient registration
    for ``phone`` (which the caller has just proven possession of via OTP).

    It carries no ``sub``/``sub_type``/``clinic_id``, so it can't be used as a
    session token on any patient/staff endpoint — only ``patient/register``
    accepts it, and only for the exact phone it names. Short-lived by design.
    """
    expire = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(minutes=REGISTRATION_TOKEN_EXPIRE_MINUTES)
    to_encode = {
        "phone": phone,
        "scope": REGISTRATION_TOKEN_SCOPE,
        "exp": expire,
        "jti": secrets.token_hex(16),
        "type": "registration",
    }
    return jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)


def decode_registration_token(token: str) -> str:
    """Validate a registration token and return the verified phone it authorizes.

    Raises 401 if the token is missing/expired/malformed or is any other kind of
    token (access/refresh), so a normal session token can't be used to register.
    """
    if not token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Registration requires a verified phone. Please request and verify an OTP first.",
        )
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
    except jwt.ExpiredSignatureError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Registration session expired. Please request a new OTP.",
        )
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid registration token.")
    if payload.get("scope") != REGISTRATION_TOKEN_SCOPE or payload.get("type") != "registration":
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid registration token.")
    phone = payload.get("phone")
    if not phone:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid registration token.")
    return phone


import hashlib
from sqlalchemy import select
async def create_refresh_token(data: dict, db: AsyncSession) -> str:
    to_encode = data.copy()
    expire = datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=REFRESH_TOKEN_EXPIRE_DAYS)
    to_encode.update({"exp": expire, "jti": secrets.token_hex(16), "type": "refresh"})
    token = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    
    token_hash = hashlib.sha256(token.encode()).hexdigest()
    rt = RefreshToken(
        user_id=as_uuid(data.get("sub")),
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
        .filter(ClinicStaff.id == as_uuid(staff_id), ClinicStaff.is_active.is_(True)))).scalars().first()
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
        .filter(Patient.id == as_uuid(patient_id)))).scalars().first()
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


def as_uuid(value: str | UUID | None) -> UUID | None:
    """Coerce a JWT claim (``token.get("clinic_id")``, ``token.get("sub")``, …)
    to a real ``uuid.UUID``.

    JWT payloads are JSON, so every id pulled out of a decoded token is a plain
    ``str`` — never a ``uuid.UUID`` — even though it names a UUID primary/
    foreign key. Both UUID column types in use here
    (``sqlalchemy.dialects.postgresql.UUID(as_uuid=True)`` and SQLAlchemy's own
    ``Uuid(as_uuid=True)``) require a real ``UUID`` instance to bind as a query
    parameter: a raw string crashes the bind processor
    (``AttributeError: 'str' object has no attribute 'hex'``) on SQLite, and
    is fragile on asyncpg. This bug recurred multiple times (vitals, visits,
    several prescriptions endpoints) before being consolidated here — call
    this at every site that takes an id off the token and uses it in a
    SQLAlchemy filter/comparison/FK assignment, instead of an ad-hoc
    ``UUID(str(...))`` or ``isinstance(x, str)`` check.

    Idempotent: passing an already-real ``UUID`` (or ``None``) returns it
    unchanged, so it's always safe to call regardless of what the caller
    already did.
    """
    if value is None:
        return None
    return value if isinstance(value, UUID) else UUID(str(value))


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
