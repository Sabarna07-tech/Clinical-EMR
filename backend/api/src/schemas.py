"""Pydantic schemas aligned to UUID-first multi-tenant models."""
from __future__ import annotations

from datetime import date, datetime
from typing import Any
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, computed_field


class ClinicBase(BaseModel):
    name: str
    address: str | None = None


class ClinicCreate(ClinicBase):
    pass


class ClinicResponse(ClinicBase):
    id: UUID
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class StaffPermissions(BaseModel):
    can_add_patient: bool = False
    can_manage_appointments: bool = False
    can_manage_billing: bool = False
    can_record_vitals: bool = False
    can_manage_lab_tests: bool = False
    can_manage_branch_admin: bool = False

    def to_map(self) -> dict[str, bool]:
        return {
            "can_add_patient": self.can_add_patient,
            "can_manage_appointments": self.can_manage_appointments,
            "can_manage_billing": self.can_manage_billing,
            "can_record_vitals": self.can_record_vitals,
            "can_manage_lab_tests": self.can_manage_lab_tests,
            "can_manage_branch_admin": self.can_manage_branch_admin,
        }


class StaffBase(BaseModel):
    clinic_id: UUID
    phone: str
    name: str
    role: str
    is_active: bool = True


class StaffCreateRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    name: str
    phone: str
    role: str
    permissions: dict[str, bool] = Field(default_factory=dict)


class StaffCreate(StaffBase):
    permissions: StaffPermissions = StaffPermissions()


class StaffUpdate(BaseModel):
    phone: str | None = None
    name: str | None = None
    role: str | None = None
    is_active: bool | None = None
    permissions: StaffPermissions | None = None


class StaffResponse(StaffBase):
    id: UUID
    created_at: datetime
    permissions: dict[str, Any] = Field(default_factory=dict)
    can_add_patient: bool = False
    can_manage_appointments: bool = False
    can_manage_billing: bool = False
    can_record_vitals: bool = False
    can_manage_lab_tests: bool = False
    can_manage_branch_admin: bool = False

    model_config = ConfigDict(from_attributes=True)


class PatientBase(BaseModel):
    clinic_id: UUID
    phone: str
    name: str
    dob: date | None = None
    blood_group: str | None = None


class PatientCreate(PatientBase):
    pass


class PatientResponse(PatientBase):
    id: UUID

    model_config = ConfigDict(from_attributes=True)


class AppointmentBase(BaseModel):
    clinic_id: UUID
    patient_id: UUID
    doctor_id: UUID
    appointment_date: date
    appointment_time: str
    status: str = "pending"
    reason: str | None = None


class AppointmentCreate(AppointmentBase):
    pass


class AppointmentResponse(AppointmentBase):
    id: UUID

    model_config = ConfigDict(from_attributes=True)


class PrescriptionBase(BaseModel):
    clinic_id: UUID
    visit_id: UUID
    medicine_name: str
    dosage: str | None = None
    frequency: str | None = None
    duration: str | None = None
    instructions: str | None = None


class PrescriptionCreate(PrescriptionBase):
    pass


class PrescriptionResponse(PrescriptionBase):
    id: UUID

    model_config = ConfigDict(from_attributes=True)


class VisitBase(BaseModel):
    clinic_id: UUID
    patient_id: UUID
    doctor_id: UUID
    appointment_id: UUID | None = None
    visit_date: date
    chief_complaint: str | None = None
    diagnosis: str | None = None
    notes: str | None = None


class VisitCreate(VisitBase):
    pass


class VisitResponse(VisitBase):
    id: UUID

    model_config = ConfigDict(from_attributes=True)


class VitalSignBase(BaseModel):
    clinic_id: UUID
    patient_id: UUID
    recorded_by: UUID
    systolic_bp: int | None = None
    diastolic_bp: int | None = None
    blood_glucose: float | None = None
    body_weight: float | None = None
    recorded_at: datetime | None = None


class VitalSignCreate(VitalSignBase):
    pass


class VitalSignResponse(VitalSignBase):
    id: UUID

    model_config = ConfigDict(from_attributes=True)


class MedicalRecordBase(BaseModel):
    clinic_id: UUID
    patient_id: UUID
    record_type: str
    title: str
    file_url: str
    upload_date: datetime | None = None


class MedicalRecordCreate(MedicalRecordBase):
    pass


class MedicalRecordResponse(MedicalRecordBase):
    id: UUID

    model_config = ConfigDict(from_attributes=True)


class SlotResponse(BaseModel):
    time_slots: list[str]


class MedicineResponse(BaseModel):
    """Response schema for a single medicine from the 254k Indian medicine master table."""

    id: int
    name: str | None = None
    short_composition1: str | None = None
    short_composition2: str | None = None
    type: str | None = None
    manufacturer_name: str | None = None
    Is_discontinued: bool = False
    pack_size_label: str | None = None

    @computed_field
    @property
    def generic_name(self) -> str:
        """Combined salt composition, omitting null / 'null' / empty values."""
        parts = [
            s for s in [self.short_composition1, self.short_composition2]
            if s and s.strip().lower() not in ("null", "")
        ]
        return " + ".join(parts)

    model_config = ConfigDict(from_attributes=True)


class LoginRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    phone: str
    clinic_id: UUID | None = None


class RequestOtpRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    phone: str
    clinic_id: UUID | None = None


class VerifyOtpRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    phone: str
    otp: str
    clinic_id: UUID | None = None


class PatientLoginRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    phone: str
    clinic_id: UUID | None = None


class DoctorRegisterRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    name: str
    phone: str
    qualifications: str | None = None
    specialization: str | None = None
    registration_number: str | None = None
    clinic_name: str
    clinic_address: str | None = None
    clinic_phone: str | None = None
