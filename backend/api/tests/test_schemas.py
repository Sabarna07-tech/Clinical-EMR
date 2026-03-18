import sys
from datetime import datetime
from pathlib import Path
from uuid import uuid4

import pytest
from pydantic import ValidationError

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.schemas import DoctorRegisterRequest, LoginRequest, StaffResponse


def test_doctor_register_request_accepts_valid_payload():
    payload = DoctorRegisterRequest(
        phone="1234567890",
        name="Dr. Jane Doe",
        specialization="General Medicine",
        qualifications="MBBS, MD",
        clinic_name="PulseDesk Clinic",
        clinic_address="Salt Lake, Kolkata",
    )

    assert payload.phone == "1234567890"
    assert payload.name == "Dr. Jane Doe"
    assert payload.specialization == "General Medicine"
    assert payload.qualifications == "MBBS, MD"
    assert payload.clinic_name == "PulseDesk Clinic"
    assert payload.clinic_address == "Salt Lake, Kolkata"


def test_doctor_register_request_rejects_missing_required_fields():
    with pytest.raises(ValidationError) as error:
        DoctorRegisterRequest(
            phone="1234567890",
            name="Dr. Jane Doe",
            specialization="General Medicine",
            clinic_address="Salt Lake, Kolkata",
        )

    assert "clinic_name" in str(error.value)


def test_doctor_register_request_strips_whitespace_from_required_strings():
    payload = DoctorRegisterRequest(
        phone=" 1234567890 ",
        name=" Dr. Jane Doe ",
        specialization=" General Medicine ",
        clinic_name=" PulseDesk Clinic ",
        clinic_address=" Salt Lake, Kolkata ",
    )

    assert payload.phone == "1234567890"
    assert payload.name == "Dr. Jane Doe"
    assert payload.specialization == "General Medicine"
    assert payload.clinic_name == "PulseDesk Clinic"
    assert payload.clinic_address == "Salt Lake, Kolkata"


def test_login_request_accepts_valid_phone():
    payload = LoginRequest(phone="1234567890")
    assert payload.phone == "1234567890"


def test_login_request_rejects_missing_phone():
    with pytest.raises(ValidationError) as error:
        LoginRequest()

    assert "phone" in str(error.value)


def test_staff_response_accepts_full_payload():
    staff_id = uuid4()
    clinic_id = uuid4()
    now = datetime.utcnow()

    payload = StaffResponse(
        id=staff_id,
        clinic_id=clinic_id,
        name="Dr. Jane Doe",
        role="Doctor",
        phone="1234567890",
        is_active=True,
        created_at=now,
        permissions={"can_add_patient": True},
        can_add_patient=True,
        can_manage_appointments=True,
        can_manage_billing=True,
        can_record_vitals=True,
        can_manage_lab_tests=True,
        can_manage_branch_admin=True,
    )

    dumped = payload.model_dump()
    assert dumped["id"] == staff_id
    assert dumped["clinic_id"] == clinic_id
    assert dumped["role"] == "Doctor"
    assert dumped["can_manage_branch_admin"] is True


def test_staff_response_rejects_missing_required_fields():
    with pytest.raises(ValidationError) as error:
        StaffResponse(
            name="Frontdesk Executive",
            role="FrontDesk",
            phone="0987654321",
            can_add_patient=True,
            can_manage_appointments=True,
            can_manage_billing=False,
            can_record_vitals=False,
            can_manage_lab_tests=False,
            can_manage_branch_admin=False,
        )

    assert "id" in str(error.value)
