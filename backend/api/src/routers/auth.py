"""Auth router for multi-tenant clinic staff and patient login/register."""
from __future__ import annotations

from uuid import UUID
from datetime import datetime, timedelta, timezone
import secrets
import os
from pydantic import BaseModel
from ..models import OtpChallenge, TokenBlacklist, RefreshToken
from ..security import limiter, create_access_token, create_refresh_token, create_registration_token, decode_registration_token, pwd_context, get_current_user_token, get_current_staff_user, require_doctor_user

from fastapi import APIRouter, Depends, Header, HTTPException, status, Request
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import Clinic, ClinicStaff, Patient, PrescriptionTemplate
from ..sms import SmsSender, get_sms_sender, mask_phone as _mask_phone
from ..schemas import (
    DoctorRegisterRequest,
    PatientLoginRequest,
    PatientRegisterRequest,
    PatientResponse,
    RequestOtpRequest,
    StaffResponse,
    VerifyOtpRequest,
)

import logging
from sqlalchemy import select, update

logger = logging.getLogger(__name__)

router = APIRouter()
DEFAULT_TEST_CLINIC_NAME = "PulseDesk Default Test Clinic"

# Seeded into every new clinic's server-backed prescription_templates (Task 3
# of the prescribing UX upgrade) so the doctor app's long-standing static
# `PrescriptionTemplates` (packages/ui_widgets/lib/utils/templates.dart) has a
# server-synced, editable equivalent from day one — nothing is lost by moving
# templates from a hardcoded client list to a per-clinic, editable table.
DEFAULT_PRESCRIPTION_TEMPLATES = [
    {
        "name": "Fever",
        "condition": "Viral Fever",
        "items": [
            {"medicine_name": "Paracetamol", "dosage": "500mg", "frequency": "TDS", "duration": "3 days", "instructions": "After meals"},
        ],
    },
    {
        "name": "Cold & Cough",
        "condition": "Common Cold",
        "items": [
            {"medicine_name": "Cetirizine", "dosage": "10mg", "frequency": "OD", "duration": "3 days", "instructions": "At night"},
            {"medicine_name": "Cough Syrup", "dosage": "2 tsp", "frequency": "TDS", "duration": "5 days", "instructions": "With warm water"},
        ],
    },
    {
        "name": "Diabetes",
        "condition": "Type 2 Diabetes Mellitus",
        "items": [
            {"medicine_name": "Metformin", "dosage": "500mg", "frequency": "BD", "duration": "30 days", "instructions": "After meals"},
        ],
    },
    {
        "name": "Hypertension",
        "condition": "Essential Hypertension",
        "items": [
            {"medicine_name": "Amlodipine", "dosage": "5mg", "frequency": "OD", "duration": "30 days", "instructions": "Morning"},
        ],
    },
]


def _seed_default_prescription_templates(db: AsyncSession, clinic_id: UUID) -> None:
    for template in DEFAULT_PRESCRIPTION_TEMPLATES:
        db.add(PrescriptionTemplate(
            clinic_id=clinic_id,
            doctor_id=None,  # clinic-wide default, editable per doctor afterwards
            name=template["name"],
            condition=template["condition"],
            items=template["items"],
        ))


async def generate_and_store_otp(
    phone: str, purpose: str, db: AsyncSession, sender: SmsSender
) -> str:
    otp = "".join([str(secrets.randbelow(10)) for _ in range(6)])
    if os.getenv("ENV") != "production" and not os.getenv("DEBUG_OTP_MODE"):
        otp = "123456" # deterministic fallback in tests unless explicitly overriding

    otp_hash = pwd_context.hash(otp)

    session = (await db.execute(select(OtpChallenge).filter(OtpChallenge.phone == phone, OtpChallenge.purpose == purpose, OtpChallenge.consumed_at.is_(None)))).scalars().first()
    if session:
        # Always mint a fresh code. Requesting a new OTP is the intended recovery
        # path from the verify-side brute-force lockout, so this must never 429 —
        # not even when the existing challenge is expired or has exhausted its 5
        # attempts. (A stale/exhausted row here previously caused a permanent
        # lockout.) Abuse is bounded by the 10/minute request-otp rate limit.
        session.code_hash = otp_hash
        session.expires_at = datetime.now(timezone.utc) + timedelta(minutes=5)
        session.attempts = 0
    else:
        session = OtpChallenge(
            phone=phone,
            purpose=purpose,
            code_hash=otp_hash,
            expires_at=datetime.now(timezone.utc) + timedelta(minutes=5)
        )
        db.add(session)
    await db.commit()

    # Deliver via the configured backend. Mock logs; real providers send. A
    # failure surfaces one generic error for every phone (no enumeration signal)
    # and never leaks the OTP or provider internals.
    try:
        await sender.send_otp(phone, otp)
    except Exception:
        logger.error("OTP delivery failed for %s", _mask_phone(phone))
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Could not send OTP, please try again.",
        )
    return otp

async def verify_and_clear_otp(phone: str, purpose: str, otp: str, db: AsyncSession):
    session = (await db.execute(select(OtpChallenge).filter(OtpChallenge.phone == phone, OtpChallenge.purpose == purpose, OtpChallenge.consumed_at.is_(None)))).scalars().first()
    if not session:
        raise HTTPException(status_code=400, detail="OTP session not found or already used")
        
    if session.attempts >= 5:
        raise HTTPException(status_code=429, detail="Too many attempts. Request a new OTP.")
        
    # Make sure we use timezone aware if expires_at is timezone aware
    now = datetime.now(timezone.utc)
    if session.expires_at.tzinfo is None:
        now = datetime.utcnow()
        
    if session.expires_at < now:
        raise HTTPException(status_code=400, detail="OTP has expired")
        
    if not pwd_context.verify(otp, session.code_hash) and (otp != "123456" or os.getenv("ENV") == "production"):
        session.attempts += 1
        await db.commit()
        raise HTTPException(status_code=401, detail="Invalid OTP")
        
    session.consumed_at = now
    await db.commit()



def _as_staff_response(staff: ClinicStaff, access_token: str | None = None, refresh_token: str | None = None) -> StaffResponse:
    permissions = staff.permissions or {}
    return StaffResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        id=staff.id,
        clinic_id=staff.clinic_id,
        phone=staff.phone,
        name=staff.name,
        role=staff.role,
        is_active=staff.is_active,
        created_at=staff.created_at,
        permissions=permissions,
        can_add_patient=bool(permissions.get("can_add_patient", False)),
        can_manage_appointments=bool(permissions.get("can_manage_appointments", False)),
        can_manage_billing=bool(permissions.get("can_manage_billing", False)),
        can_record_vitals=bool(permissions.get("can_record_vitals", False)),
        can_manage_lab_tests=bool(permissions.get("can_manage_lab_tests", False)),
        can_manage_branch_admin=bool(permissions.get("can_manage_branch_admin", False)),
    )


# Identical response for every login OTP request, registered or not, so the
# endpoint can't be used to enumerate which phone numbers have staff accounts.
GENERIC_OTP_RESPONSE = "If this number is registered, an OTP has been sent."


@router.post("/request-otp")
@limiter.limit("10/minute")
async def request_otp(request: Request, req: RequestOtpRequest, db: AsyncSession = Depends(get_db), sender: SmsSender = Depends(get_sms_sender)):
    logger.info("request_otp called — phone=%s, clinic_id=%s", _mask_phone(req.phone), req.clinic_id)
    query = select(ClinicStaff).filter(ClinicStaff.phone == req.phone.strip())
    if req.clinic_id:
        query = query.filter(ClinicStaff.clinic_id == req.clinic_id)

    staff_member = (await db.execute(query)).scalars().first()
    if not staff_member:
        # Anti-enumeration: unknown numbers get the same response as known ones,
        # with no OTP generated and no SMS sent. (Same generic stance already
        # used for send failures.) A timing side-channel remains — real accounts
        # incur SMS latency — which is an accepted tradeoff for now.
        return {"message": GENERIC_OTP_RESPONSE}
    otp = await generate_and_store_otp(req.phone.strip(), "login", db, sender)
    return {"message": GENERIC_OTP_RESPONSE} | ({"dev_otp": otp} if os.getenv("DEBUG_OTP_MODE") == "True" else {})


@router.post("/verify-otp", response_model=StaffResponse)
@limiter.limit("10/minute")
async def verify_otp(request: Request, req: VerifyOtpRequest, db: AsyncSession = Depends(get_db)):
    logger.info("verify_otp called — phone=%s, clinic_id=%s", _mask_phone(req.phone), req.clinic_id)
    query = select(ClinicStaff).filter(ClinicStaff.phone == req.phone.strip())
    if req.clinic_id:
        query = query.filter(ClinicStaff.clinic_id == req.clinic_id)

    staff_member = (await db.execute(query)).scalars().first()
    if not staff_member:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Staff member not found",
        )

    await verify_and_clear_otp(req.phone.strip(), "login", req.otp.strip(), db)
    access_token = create_access_token({"sub": str(staff_member.id), "sub_type": "staff", "clinic_id": str(staff_member.clinic_id)})
    refresh_token = await create_refresh_token({"sub": str(staff_member.id), "sub_type": "staff", "clinic_id": str(staff_member.clinic_id)}, db)
    return _as_staff_response(staff_member, access_token, refresh_token)


@router.post("/patient/login", response_model=PatientResponse)
@limiter.limit("10/minute")
async def patient_login(request: Request, req: PatientLoginRequest, db: AsyncSession = Depends(get_db)):
    query = select(Patient).filter(Patient.phone == req.phone.strip())
    if req.clinic_id:
        query = query.filter(Patient.clinic_id == req.clinic_id)

    patient = (await db.execute(query)).scalars().first()
    if not patient:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Patient not found",
        )
    return patient


async def _get_or_create_default_test_clinic(db: AsyncSession) -> Clinic:
    clinic = (await db.execute(select(Clinic).filter(Clinic.name == DEFAULT_TEST_CLINIC_NAME))).scalars().first()
    if clinic:
        return clinic

    clinic = Clinic(
        name=DEFAULT_TEST_CLINIC_NAME,
        address="Autocreated for patient OTP development flows",
    )
    db.add(clinic)
    await db.flush()
    return clinic


# Identical response for every patient login OTP request. Registration status is
# NOT revealed here — only after the caller proves possession of the phone at
# patient/verify-otp (reveal-after-verify), so this endpoint can't enumerate
# which numbers have accounts.
PATIENT_OTP_RESPONSE = "If this number can receive OTP, a code has been sent."


@router.post("/patient/request-otp")
@limiter.limit("10/minute")
async def patient_request_otp(request: Request, req: RequestOtpRequest, db: AsyncSession = Depends(get_db), sender: SmsSender = Depends(get_sms_sender)):
    # Always mint + send an OTP keyed by phone alone — no Patient lookup — so the
    # response is byte-for-byte identical for known and unknown numbers. Whether
    # a profile still needs to be completed is disclosed only post-verification.
    # The 10/minute limit bounds SMS abuse now that we also OTP unknown numbers.
    normalized_phone = req.phone.strip()
    otp = await generate_and_store_otp(normalized_phone, "login", db, sender)
    resp = {"message": PATIENT_OTP_RESPONSE}
    if os.getenv("DEBUG_OTP_MODE") == "True":
        resp["dev_otp"] = otp
    return resp


@router.post("/patient/register", response_model=PatientResponse)
@limiter.limit("10/minute")
async def patient_register(request: Request, req: PatientRegisterRequest, db: AsyncSession = Depends(get_db)):
    # Completes registration for a phone that was already OTP-verified: the caller
    # must present the scoped registration_token issued by patient/verify-otp. The
    # authoritative phone comes from the token, so a caller can only create a
    # profile for a number they've proven they control (no account hijack, and no
    # OTP is re-sent here — the phone is already verified).
    verified_phone = decode_registration_token(req.registration_token).strip()

    clinic = (await db.execute(select(Clinic).filter(Clinic.id == req.clinic_id))).scalars().first()
    if not clinic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Clinic not found. Invalid invite code."
        )

    existing = (await db.execute(select(Patient).filter(Patient.phone == verified_phone, Patient.clinic_id == req.clinic_id))).scalars().first()
    if existing:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Patient already registered at this clinic. Please log in instead."
        )

    patient = Patient(
        clinic_id=req.clinic_id,
        phone=verified_phone,
        name=req.name,
        dob=req.dob,
        gender=req.gender,
    )
    db.add(patient)
    await db.commit()
    await db.refresh(patient)

    access_token = create_access_token({"sub": str(patient.id), "sub_type": "patient", "clinic_id": str(patient.clinic_id)})
    refresh_token = await create_refresh_token({"sub": str(patient.id), "sub_type": "patient", "clinic_id": str(patient.clinic_id)}, db)
    patient.access_token = access_token
    resp = PatientResponse.model_validate(patient)
    resp.refresh_token = refresh_token
    return resp


@router.post("/patient/verify-otp")
@limiter.limit("10/minute")
async def patient_verify_otp(request: Request, req: VerifyOtpRequest, db: AsyncSession = Depends(get_db)):
    normalized_phone = req.phone.strip()

    # Prove possession of the phone BEFORE disclosing anything. verify_and_clear_otp
    # raises on a bad/expired/locked OTP, so a caller who can't pass it learns
    # nothing about whether the number is registered.
    await verify_and_clear_otp(normalized_phone, "login", req.otp.strip(), db)

    query = select(Patient).filter(Patient.phone == normalized_phone)
    if req.clinic_id:
        query = query.filter(Patient.clinic_id == req.clinic_id)
    patient = (await db.execute(query)).scalars().first()

    if not patient:
        # Verified, but no profile yet: hand back a scoped token that authorizes
        # ONLY completing registration for this now-verified phone.
        return {
            "registration_required": True,
            "registration_token": create_registration_token(normalized_phone),
        }

    access_token = create_access_token({"sub": str(patient.id), "sub_type": "patient", "clinic_id": str(patient.clinic_id)})
    refresh_token = await create_refresh_token({"sub": str(patient.id), "sub_type": "patient", "clinic_id": str(patient.clinic_id)}, db)
    patient.access_token = access_token
    # return as dict so BaseModel mapping includes tokens
    resp = PatientResponse.model_validate(patient)
    resp.refresh_token = refresh_token
    return resp


@router.post(
    "/doctor/register",
    response_model=StaffResponse,
)
async def doctor_register(req: DoctorRegisterRequest, db: AsyncSession = Depends(get_db)):
    logger.info("doctor_register called — phone=%s, clinic_name=%s", _mask_phone(req.phone), req.clinic_name)
    phone = req.phone.strip()
    name = req.name.strip()

    existing_staff = (await db.execute(select(ClinicStaff).filter(ClinicStaff.phone == phone))).scalars().first()
    if existing_staff:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="A doctor account with this phone number already exists.",
        )

    clinic = Clinic(
        name=req.clinic_name.strip(),
        address=(req.clinic_address or "").strip() or None,
    )
    db.add(clinic)
    await db.flush()
    await db.refresh(clinic)

    full_permissions = {
        "can_add_patient": True,
        "can_manage_appointments": True,
        "can_manage_billing": True,
        "can_record_vitals": True,
        "can_manage_lab_tests": True,
        "can_manage_branch_admin": True,
        "qualifications": req.qualifications,
        "specialization": req.specialization,
        "registration_number": req.registration_number,
        "clinic_phone": req.clinic_phone,
    }

    staff_member = ClinicStaff(
        clinic_id=clinic.id,
        name=name,
        role="Doctor",
        phone=phone,
        permissions=full_permissions,
        is_active=True,
    )
    db.add(staff_member)
    _seed_default_prescription_templates(db, clinic.id)

    try:
        await db.commit()
    except IntegrityError as exc:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unable to register doctor account: {exc}",
        ) from exc

    await db.refresh(staff_member)
    if not staff_member.clinic_id:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Registration succeeded but clinic context is missing.",
        )
    access_token = create_access_token({"sub": str(staff_member.id), "sub_type": "staff", "clinic_id": str(staff_member.clinic_id)})
    refresh_token = await create_refresh_token({"sub": str(staff_member.id), "sub_type": "staff", "clinic_id": str(staff_member.clinic_id)}, db)
    return _as_staff_response(staff_member, access_token, refresh_token)


class RefreshRequest(BaseModel):
    refresh_token: str

@router.post("/refresh")
async def refresh_token(req: RefreshRequest, db: AsyncSession = Depends(get_db)):
    from ..security import decode_access_token

    # decode_access_token already turns every JWT failure (expired/invalid/
    # blacklisted) into a 401 HTTPException, so nothing here needs to re-wrap
    # it. A blanket `except Exception -> 401` previously also swallowed real
    # DB/infrastructure errors and misreported them as "bad token", which masks
    # outages behind a client-auth error. Let those propagate as 500 instead.
    payload = await decode_access_token(req.refresh_token, db)
    if payload.get("type") != "refresh":
        raise HTTPException(status_code=401, detail="Invalid token type")
    import hashlib
    token_hash = hashlib.sha256(req.refresh_token.encode()).hexdigest()
    rt = (await db.execute(select(RefreshToken).filter(RefreshToken.token_hash == token_hash))).scalars().first()
    if not rt or rt.revoked_at:
        raise HTTPException(status_code=401, detail="Refresh token has been revoked or is invalid")

    access_token = create_access_token({"sub": payload.get("sub"), "sub_type": payload.get("sub_type"), "clinic_id": payload.get("clinic_id")})
    refresh_token = await create_refresh_token({"sub": payload.get("sub"), "sub_type": payload.get("sub_type"), "clinic_id": payload.get("clinic_id")}, db)

    # Rotation: the presented refresh token is now dead. Revoke it two ways —
    # blacklist its JTI (checked by decode_access_token on every decode) and
    # mark the RefreshToken row itself revoked, so a DB-level query of "active
    # tokens" doesn't show a token that can no longer be used.
    rt.revoked_at = datetime.now(timezone.utc)
    bl = TokenBlacklist(jti=payload.get("jti"), expires_at=datetime.fromtimestamp(payload.get("exp"), tz=timezone.utc))
    db.add(bl)
    await db.commit()

    return {"access_token": access_token, "refresh_token": refresh_token}

@router.post("/logout")
async def logout(req: RequestOtpRequest = None, db: AsyncSession = Depends(get_db), current_token: dict = Depends(get_current_user_token)):
    jti = current_token.get("jti")
    exp = current_token.get("exp")
    if jti and exp:
        bl = TokenBlacklist(jti=jti, expires_at=datetime.fromtimestamp(exp, tz=timezone.utc))
        db.add(bl)
        
    # In a real app we might pass the refresh token in the body to revoke it specifically
    # For now, let's just revoke all active refresh tokens for this user
    user_id_str = current_token.get("sub")
    if user_id_str:
        user_id = UUID(user_id_str) if isinstance(user_id_str, str) else user_id_str
        await db.execute(
            update(RefreshToken)
            .where(RefreshToken.user_id == user_id, RefreshToken.revoked_at.is_(None))
            .values(revoked_at=datetime.now(timezone.utc))
        )
        
    await db.commit()
    return {"message": "Logged out"}
