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
    can_manage_ambulance: bool = False
    can_manage_pharmacy: bool = False

    def to_map(self) -> dict[str, bool]:
        return {
            "can_add_patient": self.can_add_patient,
            "can_manage_appointments": self.can_manage_appointments,
            "can_manage_billing": self.can_manage_billing,
            "can_record_vitals": self.can_record_vitals,
            "can_manage_lab_tests": self.can_manage_lab_tests,
            "can_manage_branch_admin": self.can_manage_branch_admin,
            "can_manage_ambulance": self.can_manage_ambulance,
            "can_manage_pharmacy": self.can_manage_pharmacy,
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
    can_manage_pharmacy: bool = False
    access_token: str | None = None
    refresh_token: str | None = None

    model_config = ConfigDict(from_attributes=True)


class PatientBase(BaseModel):
    clinic_id: UUID
    phone: str
    name: str
    dob: date | None = None
    gender: str | None = None
    blood_group: str | None = None
    abha_id: str | None = None
    abha_address: str | None = None
    address_line: str | None = None
    city: str | None = None
    state: str | None = None
    pincode: str | None = None
    emergency_contact: str | None = None
    emergency_phone: str | None = None
    preferred_language: str = "en"
    privacy_settings: dict[str, Any] = Field(default_factory=dict)


class PatientCreate(PatientBase):
    pass


class PatientRegisterRequest(BaseModel):
    phone: str
    name: str
    clinic_id: UUID
    dob: date | None = None
    gender: str | None = None
    # Scoped token from patient/verify-otp proving the phone was OTP-verified.
    # The authoritative phone is taken from this token, not from ``phone``.
    registration_token: str | None = None


class PatientUpdate(BaseModel):
    phone: str | None = None
    name: str | None = None
    dob: date | None = None
    gender: str | None = None
    blood_group: str | None = None
    abha_id: str | None = None
    abha_address: str | None = None
    address_line: str | None = None
    city: str | None = None
    state: str | None = None
    pincode: str | None = None
    emergency_contact: str | None = None
    emergency_phone: str | None = None
    preferred_language: str | None = None
    privacy_settings: dict[str, Any] | None = None


class PatientResponse(PatientBase):
    id: UUID
    access_token: str | None = None
    refresh_token: str | None = None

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


# ---------------------------------------------------------------------------
# E-Prescription schemas
# ---------------------------------------------------------------------------

class PrescriptionItemSchema(BaseModel):
    medicine_name: str
    composition: str | None = None
    dosage: str | None = None
    frequency: str | None = None
    duration: str | None = None
    route: str | None = None
    # Structured dosage builder additions — optional/additive so existing
    # clients that don't send them are unaffected.
    timing: str | None = None
    quantity: str | None = None
    instructions: str | None = None


class PrescriptionOrderCreate(BaseModel):
    clinic_id: UUID
    visit_id: UUID
    patient_id: UUID
    doctor_id: UUID
    instructions: str | None = None
    items: list[PrescriptionItemSchema] = []


class PrescriptionItemResponse(PrescriptionItemSchema):
    id: UUID
    order_id: UUID

    model_config = ConfigDict(from_attributes=True)


class PrescriptionOrderResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    visit_id: UUID
    patient_id: UUID
    doctor_id: UUID
    version: int
    parent_id: UUID | None = None
    status: str
    signed_by: UUID | None = None
    signed_at: datetime | None = None
    content_hash: str | None = None
    pharmacy_status: str | None = None
    pharmacy_notes: str | None = None
    instructions: str | None = None
    created_at: datetime
    items: list[PrescriptionItemResponse] = []

    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------------------------
# Frequent meds / favorites (doctor prescribing profile)
# ---------------------------------------------------------------------------

class FrequentMedicineResponse(BaseModel):
    """A doctor's most-prescribed medicine, with their modal (most common)
    regimen for it so selecting it pre-fills their usual dose/frequency/duration."""
    medicine_name: str
    composition: str | None = None
    dosage: str | None = None
    frequency: str | None = None
    duration: str | None = None
    route: str | None = None
    timing: str | None = None
    quantity: str | None = None
    instructions: str | None = None
    use_count: int


class FavoriteMedicineCreate(BaseModel):
    medicine_name: str
    composition: str | None = None
    dosage: str | None = None
    frequency: str | None = None
    duration: str | None = None
    route: str | None = None
    timing: str | None = None
    quantity: str | None = None
    instructions: str | None = None


class FavoriteMedicineResponse(FavoriteMedicineCreate):
    id: UUID
    clinic_id: UUID
    doctor_id: UUID
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class DosageOptionsResponse(BaseModel):
    """Controlled vocabularies for the structured dosage builder."""
    frequency: list[str]
    route: list[str]
    timing: list[str]


# ---------------------------------------------------------------------------
# Prescription templates
# ---------------------------------------------------------------------------

class PrescriptionTemplateItemSchema(BaseModel):
    medicine_name: str
    composition: str | None = None
    dosage: str | None = None
    frequency: str | None = None
    duration: str | None = None
    route: str | None = None
    timing: str | None = None
    quantity: str | None = None
    instructions: str | None = None


class PrescriptionTemplateCreate(BaseModel):
    name: str
    condition: str | None = None
    doctor_id: UUID | None = None  # None = clinic-wide template
    items: list[PrescriptionTemplateItemSchema] = []


class PrescriptionTemplateUpdate(BaseModel):
    name: str | None = None
    condition: str | None = None
    items: list[PrescriptionTemplateItemSchema] | None = None


class PrescriptionTemplateResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    doctor_id: UUID | None = None
    name: str
    condition: str | None = None
    items: list[PrescriptionTemplateItemSchema] = []
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------------------------
# Billing / Invoice schemas
# ---------------------------------------------------------------------------

class InvoiceLineItemSchema(BaseModel):
    description: str
    quantity: int = 1
    unit_price: float
    hsn_code: str | None = None
    gst_rate: float = 0


class InvoiceLineItemResponse(InvoiceLineItemSchema):
    id: UUID
    invoice_id: UUID
    taxable_value: float = 0
    cgst_amount: float = 0
    sgst_amount: float = 0
    igst_amount: float = 0

    model_config = ConfigDict(from_attributes=True)


class InvoiceCreateSchema(BaseModel):
    clinic_id: UUID
    patient_id: UUID
    visit_id: UUID | None = None
    notes: str | None = None
    line_items: list[InvoiceLineItemSchema] = []


class InvoiceResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    patient_id: UUID
    visit_id: UUID | None = None
    total_amount: float
    paid_amount: float
    status: str
    notes: str | None = None
    created_at: datetime
    updated_at: datetime
    line_items: list[InvoiceLineItemResponse] = []

    model_config = ConfigDict(from_attributes=True)

    @computed_field
    @property
    def taxable_value_total(self) -> float:
        return sum(li.taxable_value for li in self.line_items)

    @computed_field
    @property
    def cgst_total(self) -> float:
        return sum(li.cgst_amount for li in self.line_items)

    @computed_field
    @property
    def sgst_total(self) -> float:
        return sum(li.sgst_amount for li in self.line_items)

    @computed_field
    @property
    def igst_total(self) -> float:
        return sum(li.igst_amount for li in self.line_items)


class InvoicePayRequest(BaseModel):
    amount: float = Field(..., gt=0, description="Payment amount")
    payment_method: str | None = None  # cash, card, upi, etc.
    notes: str | None = None


class GstReportRow(BaseModel):
    gst_rate: float
    taxable_value: float
    cgst_amount: float
    sgst_amount: float
    igst_amount: float


class GstReportResponse(BaseModel):
    from_date: date
    to_date: date
    rows: list[GstReportRow]
    grand_taxable_value: float
    grand_tax: float


# ---------------------------------------------------------------------------
# Report schemas
# ---------------------------------------------------------------------------

class ReportResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    patient_id: UUID
    visit_id: UUID | None = None
    report_type: str
    title: str
    file_name: str | None = None
    file_size: int | None = None
    mime_type: str | None = None
    is_deleted: bool = False
    uploaded_at: datetime
    uploaded_by: UUID | None = None

    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------------------------
# Reminder schemas
# ---------------------------------------------------------------------------

class ReminderCreate(BaseModel):
    clinic_id: UUID
    patient_id: UUID
    reminder_type: str = "custom"  # follow_up | medication | appointment | lab_test | custom
    title: str
    description: str | None = None
    due_date: date


class ReminderResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    patient_id: UUID
    created_by: UUID
    reminder_type: str
    title: str
    description: str | None = None
    due_date: date
    status: str
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------------------------
# Doctor Slot schemas
# ---------------------------------------------------------------------------

class DoctorSlotCreate(BaseModel):
    day_of_week: int = Field(..., ge=0, le=6, description="0=Monday, 6=Sunday")
    start_time: str  # "09:00"
    end_time: str    # "09:30"


class DoctorSlotResponse(BaseModel):
    id: UUID
    doctor_id: UUID
    clinic_id: UUID
    day_of_week: int
    start_time: str
    end_time: str
    is_active: bool

    model_config = ConfigDict(from_attributes=True)


class WeeklyScheduleCreate(BaseModel):
    """Bulk set of slots for a doctor's weekly schedule."""
    clinic_id: UUID
    slots: list[DoctorSlotCreate]


class SlotOverrideCreate(BaseModel):
    clinic_id: UUID
    override_date: date
    is_available: bool = True
    start_time: str | None = None
    end_time: str | None = None
    reason: str | None = None


class SlotOverrideResponse(BaseModel):
    id: UUID
    doctor_id: UUID
    clinic_id: UUID
    override_date: date
    is_available: bool
    start_time: str | None = None
    end_time: str | None = None
    reason: str | None = None

    model_config = ConfigDict(from_attributes=True)


class AvailableSlotsResponse(BaseModel):
    """Dynamic response: available slots for a date after removing booked ones."""
    doctor_id: UUID
    date: date
    time_slots: list[str]
    is_override: bool = False
    override_reason: str | None = None


# ---------------------------------------------------------------------------
# Clinical Safety schemas
# ---------------------------------------------------------------------------

class PatientAllergyCreate(BaseModel):
    clinic_id: UUID
    allergen: str
    reaction: str | None = None
    severity: str = "unknown"  # mild | moderate | severe | unknown


class PatientAllergyResponse(BaseModel):
    id: UUID
    patient_id: UUID
    clinic_id: UUID
    allergen: str
    reaction: str | None = None
    severity: str
    recorded_by: UUID | None = None
    recorded_at: datetime

    model_config = ConfigDict(from_attributes=True)


class SafetyCheckRequest(BaseModel):
    """Request to check a proposed prescription for safety issues."""
    clinic_id: UUID
    patient_id: UUID
    medicines: list[PrescriptionItemSchema]


class InteractionWarningSchema(BaseModel):
    drug_a: str
    drug_b: str
    severity: str  # info | warning | critical
    description: str
    category: str  # drug-drug | drug-allergy | contraindication


class SafetyCheckResponse(BaseModel):
    patient_id: UUID
    has_warnings: bool = False
    warnings: list[InteractionWarningSchema] = []
    allergies_checked: int = 0
    medicines_checked: int = 0


class DrugInteractionCheckRequest(BaseModel):
    """Check a list of medicine names for known interactions."""
    medicine_names: list[str]
    compositions: list[str] | None = None


# ---------------------------------------------------------------------------
# Audit Log schemas
# ---------------------------------------------------------------------------

class AuditLogResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    staff_id: UUID
    action: str
    entity_type: str
    entity_id: str | None = None
    details: dict[str, Any] = Field(default_factory=dict)
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


# ---------------------------------------------------------------------------
# Patient-Centric Architecture Schemas
# ---------------------------------------------------------------------------

class ConsentLogResponse(BaseModel):
    id: UUID
    patient_id: UUID
    clinic_id: UUID
    consent_type: str
    status: str
    granted_at: datetime
    revoked_at: datetime | None = None
    artifact_ref: str | None = None

    model_config = ConfigDict(from_attributes=True)


class PatientRelationResponse(BaseModel):
    id: UUID
    primary_patient_id: UUID
    proxy_patient_id: UUID
    relationship_type: str
    access_level: str

    model_config = ConfigDict(from_attributes=True)


class TeleconsultSessionResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    patient_id: UUID
    doctor_id: UUID
    appointment_id: UUID | None = None
    status: str
    meeting_link: str | None = None
    started_at: datetime | None = None
    ended_at: datetime | None = None

    model_config = ConfigDict(from_attributes=True)


class NotificationMessageResponse(BaseModel):
    id: UUID
    patient_id: UUID
    title: str
    body: str
    is_read: bool
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class ICD10CodeResponse(BaseModel):
    code: str
    description: str

    model_config = ConfigDict(from_attributes=True)


class ConsentToggleRequest(BaseModel):
    consent_type: str
    status: str
    artifact_ref: str | None = None


class PatientRelationCreate(BaseModel):
    proxy_patient_id: UUID | None = None
    phone: str | None = None
    name: str | None = None
    relationship_type: str
    access_level: str = "full"

