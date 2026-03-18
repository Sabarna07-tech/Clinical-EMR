"""Doctors router backed by clinic staff records."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import ClinicStaff
from ..schemas import SlotResponse, StaffResponse

router = APIRouter()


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


@router.get("/", response_model=list[StaffResponse])
def list_doctors(
    clinic_id: UUID = Query(...),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
):
    doctors = (
        db.query(ClinicStaff)
        .filter(ClinicStaff.clinic_id == clinic_id, ClinicStaff.role == "Doctor")
        .offset(skip)
        .limit(limit)
        .all()
    )
    return [_as_staff_response(staff) for staff in doctors]


@router.get("/{doctor_id}", response_model=StaffResponse)
def get_doctor(doctor_id: UUID, clinic_id: UUID = Query(...), db: Session = Depends(get_db)):
    doctor = (
        db.query(ClinicStaff)
        .filter(
            ClinicStaff.id == doctor_id,
            ClinicStaff.clinic_id == clinic_id,
            ClinicStaff.role == "Doctor",
        )
        .first()
    )
    if not doctor:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Doctor not found")
    return _as_staff_response(doctor)


@router.get("/{doctor_id}/slots", response_model=SlotResponse)
def get_doctor_slots(doctor_id: UUID, clinic_id: UUID = Query(...), db: Session = Depends(get_db)):
    doctor = (
        db.query(ClinicStaff)
        .filter(
            ClinicStaff.id == doctor_id,
            ClinicStaff.clinic_id == clinic_id,
            ClinicStaff.role == "Doctor",
        )
        .first()
    )
    if not doctor:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Doctor not found")

    return SlotResponse(time_slots=["09:00", "10:00", "11:30"])
