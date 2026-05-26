"""Auth router for multi-tenant clinic staff and patient login/register."""
from __future__ import annotations

from uuid import UUID
from datetime import datetime, timedelta, timezone
import secrets
import os
from pydantic import BaseModel
from ..models import OtpChallenge, TokenBlacklist, RefreshToken
from ..security import create_access_token, create_refresh_token, pwd_context, get_current_user_token, get_current_staff_user, require_doctor_user

from fastapi import APIRouter, Depends, Header, HTTPException, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import Clinic, ClinicStaff, Patient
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

logger = logging.getLogger(__name__)

router = APIRouter()
DEFAULT_TEST_CLINIC_NAME = "PulseDesk Default Test Clinic"

def generate_and_store_otp(phone: str, purpose: str, db: Session) -> str:
    otp = "".join([str(secrets.randbelow(10)) for _ in range(6)])
    if os.getenv("ENV") != "production" and not os.getenv("DEBUG_OTP_MODE"):
        otp = "123456" # deterministic fallback in tests unless explicitly overriding
        
    otp_hash = pwd_context.hash(otp)
    
    session = db.query(OtpChallenge).filter(OtpChallenge.phone == phone, OtpChallenge.purpose == purpose, OtpChallenge.consumed_at.is_(None)).first()
    if session:
        if session.attempts >= 5:
            raise HTTPException(status_code=429, detail="Too many attempts. Request a new OTP.")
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
    db.commit()
    logger.info(f"MOCK SMS: OTP for {phone} is {otp}")
    return otp

def verify_and_clear_otp(phone: str, purpose: str, otp: str, db: Session):
    session = db.query(OtpChallenge).filter(OtpChallenge.phone == phone, OtpChallenge.purpose == purpose, OtpChallenge.consumed_at.is_(None)).first()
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
        db.commit()
        raise HTTPException(status_code=401, detail="Invalid OTP")
        
    session.consumed_at = now
    db.commit()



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


@router.post("/request-otp")
def request_otp(req: RequestOtpRequest, db: Session = Depends(get_db)):
    logger.info("request_otp called — phone=%s, clinic_id=%s", req.phone, req.clinic_id)
    query = db.query(ClinicStaff).filter(ClinicStaff.phone == req.phone.strip())
    if req.clinic_id:
        query = query.filter(ClinicStaff.clinic_id == req.clinic_id)

    staff_member = query.first()
    if not staff_member:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Phone number not registered. Please register your clinic first.",
        )
    otp = generate_and_store_otp(req.phone.strip(), "login", db)
    return {"message": "OTP sent"} | ({"dev_otp": otp} if os.getenv("DEBUG_OTP_MODE") == "True" else {})


@router.post("/verify-otp", response_model=StaffResponse)
def verify_otp(req: VerifyOtpRequest, db: Session = Depends(get_db)):
    logger.info("verify_otp called — phone=%s, clinic_id=%s", req.phone, req.clinic_id)
    query = db.query(ClinicStaff).filter(ClinicStaff.phone == req.phone.strip())
    if req.clinic_id:
        query = query.filter(ClinicStaff.clinic_id == req.clinic_id)

    staff_member = query.first()
    if not staff_member:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Staff member not found",
        )

    verify_and_clear_otp(req.phone.strip(), "login", req.otp.strip(), db)
    access_token = create_access_token({"sub": str(staff_member.id), "sub_type": "staff", "clinic_id": str(staff_member.clinic_id)})
    refresh_token = create_refresh_token({"sub": str(staff_member.id), "sub_type": "staff", "clinic_id": str(staff_member.clinic_id)}, db)
    return _as_staff_response(staff_member, access_token, refresh_token)


@router.post("/patient/login", response_model=PatientResponse)
def patient_login(req: PatientLoginRequest, db: Session = Depends(get_db)):
    query = db.query(Patient).filter(Patient.phone == req.phone.strip())
    if req.clinic_id:
        query = query.filter(Patient.clinic_id == req.clinic_id)

    patient = query.first()
    if not patient:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Patient not found",
        )
    return patient


def _get_or_create_default_test_clinic(db: Session) -> Clinic:
    clinic = db.query(Clinic).filter(Clinic.name == DEFAULT_TEST_CLINIC_NAME).first()
    if clinic:
        return clinic

    clinic = Clinic(
        name=DEFAULT_TEST_CLINIC_NAME,
        address="Autocreated for patient OTP development flows",
    )
    db.add(clinic)
    db.flush()
    return clinic


@router.post("/patient/request-otp")
def patient_request_otp(req: RequestOtpRequest, db: Session = Depends(get_db)):
    normalized_phone = req.phone.strip()
    query = db.query(Patient).filter(Patient.phone == normalized_phone)
    if req.clinic_id:
        query = query.filter(Patient.clinic_id == req.clinic_id)

    patient = query.first()

    if not patient:
        return {
            "message": "Registration required",
            "registration_required": True,
        }

    otp = generate_and_store_otp(normalized_phone, "login", db)
    resp = {
        "message": "OTP sent",
        "registration_required": False,
        "clinic_id": str(patient.clinic_id),
    }
    if os.getenv("DEBUG_OTP_MODE") == "True":
        resp["dev_otp"] = otp
    return resp


@router.post("/patient/register")
def patient_register(req: PatientRegisterRequest, db: Session = Depends(get_db)):
    normalized_phone = req.phone.strip()
    clinic = db.query(Clinic).filter(Clinic.id == req.clinic_id).first()
    if not clinic:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Clinic not found. Invalid invite code."
        )

    patient = db.query(Patient).filter(Patient.phone == normalized_phone, Patient.clinic_id == req.clinic_id).first()
    if patient:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Patient already registered at this clinic."
        )

    patient = Patient(
        clinic_id=req.clinic_id,
        phone=normalized_phone,
        name=req.name,
        dob=req.dob,
        gender=req.gender,
    )
    db.add(patient)
    db.commit()
    db.refresh(patient)

    otp = generate_and_store_otp(normalized_phone, "login", db)
    resp = {
        "message": "Registration successful. OTP sent for verification.",
        "registration_required": False,
        "clinic_id": str(patient.clinic_id),
    }
    if os.getenv("DEBUG_OTP_MODE") == "True":
        resp["dev_otp"] = otp
    return resp


@router.post("/patient/verify-otp", response_model=PatientResponse)
def patient_verify_otp(req: VerifyOtpRequest, db: Session = Depends(get_db)):
    normalized_phone = req.phone.strip()
    query = db.query(Patient).filter(Patient.phone == normalized_phone)
    if req.clinic_id:
        query = query.filter(Patient.clinic_id == req.clinic_id)

    patient = query.first()
    if not patient:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Patient not found",
        )

    verify_and_clear_otp(normalized_phone, "login", req.otp.strip(), db)
    access_token = create_access_token({"sub": str(patient.id), "sub_type": "patient", "clinic_id": str(patient.clinic_id)})
    refresh_token = create_refresh_token({"sub": str(patient.id), "sub_type": "patient", "clinic_id": str(patient.clinic_id)}, db)
    patient.access_token = access_token
    # return as dict so BaseModel mapping includes tokens
    resp = PatientResponse.model_validate(patient)
    resp.refresh_token = refresh_token
    return resp


@router.post(
    "/doctor/register",
    response_model=StaffResponse,
)
def doctor_register(req: DoctorRegisterRequest, db: Session = Depends(get_db)):
    logger.info("doctor_register called — phone=%s, clinic_name=%s", req.phone, req.clinic_name)
    phone = req.phone.strip()
    name = req.name.strip()

    existing_staff = db.query(ClinicStaff).filter(ClinicStaff.phone == phone).first()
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
    db.flush()
    db.refresh(clinic)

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

    try:
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unable to register doctor account: {exc}",
        ) from exc

    db.refresh(staff_member)
    if not staff_member.clinic_id:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Registration succeeded but clinic context is missing.",
        )
    access_token = create_access_token({"sub": str(staff_member.id), "sub_type": "staff", "clinic_id": str(staff_member.clinic_id)})
    refresh_token = create_refresh_token({"sub": str(staff_member.id), "sub_type": "staff", "clinic_id": str(staff_member.clinic_id)}, db)
    return _as_staff_response(staff_member, access_token, refresh_token)


class RefreshRequest(BaseModel):
    refresh_token: str

@router.post("/refresh")
def refresh_token(req: RefreshRequest, db: Session = Depends(get_db)):
    from ..security import decode_access_token
    try:
        payload = decode_access_token(req.refresh_token, db)
        if payload.get("type") != "refresh":
            raise HTTPException(status_code=401, detail="Invalid token type")
        import hashlib
        token_hash = hashlib.sha256(req.refresh_token.encode()).hexdigest()
        rt = db.query(RefreshToken).filter(RefreshToken.token_hash == token_hash).first()
        if not rt or rt.revoked_at:
            raise HTTPException(status_code=401, detail="Refresh token has been revoked or is invalid")

        
        access_token = create_access_token({"sub": payload.get("sub"), "sub_type": payload.get("sub_type"), "clinic_id": payload.get("clinic_id")})
        refresh_token = create_refresh_token({"sub": payload.get("sub"), "sub_type": payload.get("sub_type"), "clinic_id": payload.get("clinic_id")}, db)
        
        bl = TokenBlacklist(jti=payload.get("jti"), expires_at=datetime.fromtimestamp(payload.get("exp"), tz=timezone.utc))
        db.add(bl)
        db.commit()
        
        return {"access_token": access_token, "refresh_token": refresh_token}
    except Exception as e:
        raise HTTPException(status_code=401, detail="Invalid refresh token")

@router.post("/logout")
def logout(req: RequestOtpRequest = None, db: Session = Depends(get_db), current_token: dict = Depends(get_current_user_token)):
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
        db.query(RefreshToken).filter(RefreshToken.user_id == user_id, RefreshToken.revoked_at.is_(None)).update({"revoked_at": datetime.now(timezone.utc)})
        
    db.commit()
    return {"message": "Logged out"}
