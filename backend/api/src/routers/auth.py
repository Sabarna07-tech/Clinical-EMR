"""Auth router for multi-tenant clinic staff and patient login/register."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, Header, HTTPException, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import Clinic, ClinicStaff, Patient
from ..schemas import (
    DoctorRegisterRequest,
    PatientLoginRequest,
    PatientResponse,
    RequestOtpRequest,
    StaffResponse,
    VerifyOtpRequest,
)

import logging

logger = logging.getLogger(__name__)

router = APIRouter()
DEV_OTP = "123456"
DEFAULT_TEST_CLINIC_NAME = "PulseDesk Default Test Clinic"


def get_current_staff_user(
    x_staff_id: UUID = Header(..., alias="X-Staff-Id"),
    db: Session = Depends(get_db),
) -> ClinicStaff:
    staff_member = (
        db.query(ClinicStaff)
        .filter(ClinicStaff.id == x_staff_id, ClinicStaff.is_active.is_(True))
        .first()
    )
    if not staff_member:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authenticated staff session is invalid or inactive.",
        )
    return staff_member


def require_doctor_user(
    current_user: ClinicStaff = Depends(get_current_staff_user),
) -> ClinicStaff:
    if current_user.role != "Doctor":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only doctors can manage clinic staff.",
        )
    return current_user


def _as_staff_response(staff: ClinicStaff) -> StaffResponse:
    permissions = staff.permissions or {}
    return StaffResponse(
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
    return {"message": "OTP sent", "dev_otp": DEV_OTP}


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

    if req.otp.strip() != DEV_OTP:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid OTP",
        )

    return _as_staff_response(staff_member)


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
    registration_required = False

    if not patient:
        default_clinic = _get_or_create_default_test_clinic(db)
        patient = Patient(
            clinic_id=default_clinic.id,
            phone=normalized_phone,
            name=f"Patient {normalized_phone[-4:] if len(normalized_phone) >= 4 else normalized_phone}",
        )
        db.add(patient)
        db.commit()
        db.refresh(patient)
        registration_required = True

    return {
        "message": "OTP sent",
        "dev_otp": DEV_OTP,
        "registration_required": registration_required,
        "clinic_id": str(patient.clinic_id),
    }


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

    if req.otp.strip() != DEV_OTP:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid OTP",
        )

    return patient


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
    return _as_staff_response(staff_member)
