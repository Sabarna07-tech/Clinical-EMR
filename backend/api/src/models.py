"""SQLAlchemy ORM models for strict multi-tenant PostgreSQL deployment."""
from __future__ import annotations

import uuid
from datetime import date, datetime

from sqlalchemy import Boolean, Date, DateTime, ForeignKey, Index, Integer, JSON, Numeric, String, Text, UniqueConstraint, func, text
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .database import Base


class Clinic(Base):
    __tablename__ = "clinics"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    address: Mapped[str | None] = mapped_column(String(400), nullable=True)
    # Registration state + GSTIN, used to decide CGST+SGST (intra-state) vs
    # IGST (inter-state) against the patient's own state on GST invoicing —
    # see routers/billing.py's _gst_split(). Nullable: clinics that predate
    # GST billing (or don't need it) simply invoice at 0%/exempt.
    state: Mapped[str | None] = mapped_column(String(100), nullable=True)
    gstin: Mapped[str | None] = mapped_column(String(15), nullable=True)
    # Branded Rx letterhead: falls back to a linked Branch/HospitalOrganization's
    # logo when one exists (see prescriptions.py's _resolve_letterhead), else this.
    logo_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)

    staff_members = relationship("ClinicStaff", back_populates="clinic", cascade="all, delete-orphan")
    patients = relationship("Patient", back_populates="clinic", cascade="all, delete-orphan")


class ClinicStaff(Base):
    __tablename__ = "clinic_staff"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    phone: Mapped[str] = mapped_column(String(20), nullable=False, unique=True)
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    role: Mapped[str] = mapped_column(String(50), nullable=False)
    permissions: Mapped[dict] = mapped_column(JSON, nullable=False, default=dict)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)

    clinic = relationship("Clinic", back_populates="staff_members")


class Patient(Base):
    __tablename__ = "patients"
    __table_args__ = (UniqueConstraint("clinic_id", "phone", name="uq_patient_clinic_phone"),)

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    phone: Mapped[str] = mapped_column(String(20), nullable=False)
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    dob: Mapped[date | None] = mapped_column(Date, nullable=True)
    blood_group: Mapped[str | None] = mapped_column(String(10), nullable=True)
    gender: Mapped[str | None] = mapped_column(String(20), nullable=True)
    
    # Patient-Centric App Fields
    abha_id: Mapped[str | None] = mapped_column(String(50), nullable=True, unique=True)
    abha_address: Mapped[str | None] = mapped_column(String(100), nullable=True, unique=True)
    address_line: Mapped[str | None] = mapped_column(String(500), nullable=True)
    city: Mapped[str | None] = mapped_column(String(100), nullable=True)
    state: Mapped[str | None] = mapped_column(String(100), nullable=True)
    pincode: Mapped[str | None] = mapped_column(String(20), nullable=True)
    emergency_contact: Mapped[str | None] = mapped_column(String(200), nullable=True)
    emergency_phone: Mapped[str | None] = mapped_column(String(20), nullable=True)
    preferred_language: Mapped[str] = mapped_column(String(10), nullable=False, default="en")
    privacy_settings: Mapped[dict] = mapped_column(JSON, nullable=False, default=dict)

    clinic = relationship("Clinic", back_populates="patients")


class Appointment(Base):
    __tablename__ = "appointments"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    doctor_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False, index=True)
    appointment_date: Mapped[date] = mapped_column(Date, nullable=False)
    appointment_time: Mapped[str] = mapped_column(String(10), nullable=False)
    status: Mapped[str] = mapped_column(String(30), default="pending", nullable=False)
    reason: Mapped[str | None] = mapped_column(Text, nullable=True)

    __table_args__ = (
        # DB-level guard against double-booking a doctor's slot. Cancelled and
        # rejected appointments are excluded so freed slots remain re-bookable.
        # Partial index is portable: SQLite and PostgreSQL both support WHERE.
        Index(
            "uq_appointment_active_slot",
            "clinic_id",
            "doctor_id",
            "appointment_date",
            "appointment_time",
            unique=True,
            sqlite_where=text("status NOT IN ('cancelled', 'rejected')"),
            postgresql_where=text("status NOT IN ('cancelled', 'rejected')"),
        ),
    )


class Visit(Base):
    __tablename__ = "visits"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    doctor_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False, index=True)
    appointment_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True),
        ForeignKey("appointments.id"),
        nullable=True,
        index=True,
    )
    visit_date: Mapped[date] = mapped_column(Date, nullable=False)
    chief_complaint: Mapped[str | None] = mapped_column(Text, nullable=True)
    diagnosis: Mapped[str | None] = mapped_column(Text, nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)


class Prescription(Base):
    __tablename__ = "prescriptions"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    visit_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("visits.id"), nullable=False, index=True)
    medicine_name: Mapped[str] = mapped_column(String(255), nullable=False)
    dosage: Mapped[str | None] = mapped_column(String(120), nullable=True)
    frequency: Mapped[str | None] = mapped_column(String(120), nullable=True)
    duration: Mapped[str | None] = mapped_column(String(120), nullable=True)
    instructions: Mapped[str | None] = mapped_column(Text, nullable=True)


class VitalSign(Base):
    __tablename__ = "vital_signs"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    recorded_by: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False, index=True)
    systolic_bp: Mapped[int | None] = mapped_column(Integer, nullable=True)
    diastolic_bp: Mapped[int | None] = mapped_column(Integer, nullable=True)
    blood_glucose: Mapped[float | None] = mapped_column(Numeric(10, 2), nullable=True)
    body_weight: Mapped[float | None] = mapped_column(Numeric(10, 2), nullable=True)
    recorded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


class MedicalRecord(Base):
    __tablename__ = "medical_records"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    record_type: Mapped[str] = mapped_column(String(50), nullable=False)
    title: Mapped[str] = mapped_column(String(255), nullable=False)
    file_url: Mapped[str] = mapped_column(String(500), nullable=False)
    upload_date: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


class MedicineMaster(Base):
    """Read-only mapping to the medicine_master table imported from the 254k Indian medicine CSV.

    The primary key is an int8 (integer), NOT a UUID — it comes from the original CSV import.
    This model is intentionally read-only (no relationships, no cascade); searches only.
    """

    __tablename__ = "medicine_master"

    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    name: Mapped[str | None] = mapped_column(String(500), nullable=True)
    short_composition1: Mapped[str | None] = mapped_column(String(500), nullable=True)
    short_composition2: Mapped[str | None] = mapped_column(String(500), nullable=True)
    type: Mapped[str | None] = mapped_column(String(100), nullable=True)
    manufacturer_name: Mapped[str | None] = mapped_column(String(500), nullable=True)
    Is_discontinued: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    pack_size_label: Mapped[str | None] = mapped_column(String(200), nullable=True)


# ---------------------------------------------------------------------------
# E-Prescription lifecycle
# ---------------------------------------------------------------------------

class PrescriptionOrder(Base):
    """A prescription order groups medicines for a single visit.

    Supports versioning (parent_id chain), signing, and pharmacy handoff.
    Lifecycle: draft → signed → sent_to_pharmacy → dispensed
    """
    __tablename__ = "prescription_orders"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    visit_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("visits.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    doctor_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False, index=True)

    # Versioning
    version: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    parent_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("prescription_orders.id"), nullable=True)

    # Signing
    status: Mapped[str] = mapped_column(String(30), nullable=False, default="draft")  # draft | signed | sent_to_pharmacy | dispensed | cancelled
    signed_by: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=True)
    signed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    content_hash: Mapped[str | None] = mapped_column(String(64), nullable=True)  # SHA-256 of items for tamper detection

    # Pharmacy handoff
    pharmacy_status: Mapped[str | None] = mapped_column(String(30), nullable=True)  # pending | sent_to_pharmacy | dispensed
    pharmacy_notes: Mapped[str | None] = mapped_column(Text, nullable=True)

    instructions: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)

    items = relationship("PrescriptionItem", back_populates="order", cascade="all, delete-orphan")


class PrescriptionItem(Base):
    """Individual medicine line within a prescription order."""
    __tablename__ = "prescription_items"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    order_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("prescription_orders.id"), nullable=False, index=True)
    medicine_name: Mapped[str] = mapped_column(String(500), nullable=False)
    composition: Mapped[str | None] = mapped_column(String(500), nullable=True)  # salt/generic from medicine_master
    dosage: Mapped[str | None] = mapped_column(String(120), nullable=True)
    frequency: Mapped[str | None] = mapped_column(String(120), nullable=True)
    duration: Mapped[str | None] = mapped_column(String(120), nullable=True)
    route: Mapped[str | None] = mapped_column(String(50), nullable=True)  # oral, topical, IV, etc.
    # Structured dosage builder (additive) — canonical values chosen from the
    # client's picker/chip vocab, still stored as plain strings so existing
    # readers (PDF/HTML rendering, pharmacy handoff) need no changes.
    timing: Mapped[str | None] = mapped_column(String(50), nullable=True)  # before food, after food, bedtime, etc.
    quantity: Mapped[str | None] = mapped_column(String(50), nullable=True)  # e.g. "10 tablets"
    instructions: Mapped[str | None] = mapped_column(Text, nullable=True)

    order = relationship("PrescriptionOrder", back_populates="items")


class DoctorFavoriteMedicine(Base):
    """A doctor-starred medicine with their default regimen for one-tap prescribing.

    Distinct from the derived "frequent meds" (computed from prescription
    history) — favorites are explicit, doctor-curated shortcuts.
    """
    __tablename__ = "doctor_favorite_medicines"
    __table_args__ = (UniqueConstraint("doctor_id", "medicine_name", name="uq_doctor_favorite_medicine"),)

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    doctor_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False, index=True)
    medicine_name: Mapped[str] = mapped_column(String(500), nullable=False)
    composition: Mapped[str | None] = mapped_column(String(500), nullable=True)
    dosage: Mapped[str | None] = mapped_column(String(120), nullable=True)
    frequency: Mapped[str | None] = mapped_column(String(120), nullable=True)
    duration: Mapped[str | None] = mapped_column(String(120), nullable=True)
    route: Mapped[str | None] = mapped_column(String(50), nullable=True)
    timing: Mapped[str | None] = mapped_column(String(50), nullable=True)
    quantity: Mapped[str | None] = mapped_column(String(50), nullable=True)
    instructions: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


class PrescriptionTemplate(Base):
    """A reusable, server-synced set of Rx item defaults for a condition.

    ``doctor_id`` is nullable: null means a clinic-wide template (e.g. the
    seeded defaults every new clinic starts with); set means a doctor's own
    personal template. Items are stored as JSON (list of item-default dicts)
    rather than a child table since they're only ever read/written whole.
    """
    __tablename__ = "prescription_templates"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    doctor_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=True, index=True)
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    condition: Mapped[str | None] = mapped_column(String(200), nullable=True)
    items: Mapped[list] = mapped_column(JSON, nullable=False, default=list)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), onupdate=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


# ---------------------------------------------------------------------------
# Billing / Invoices
# ---------------------------------------------------------------------------

class InvoiceRecord(Base):
    """Full invoice with line items, payment tracking, and status management."""
    __tablename__ = "invoices"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    visit_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("visits.id"), nullable=True, index=True)
    total_amount: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False, default=0.0)
    paid_amount: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False, default=0.0)
    status: Mapped[str] = mapped_column(String(30), nullable=False, default="draft")  # draft | issued | partially_paid | paid | cancelled
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), onupdate=lambda: datetime.utcnow(), nullable=False)

    line_items = relationship("InvoiceLineItem", back_populates="invoice", cascade="all, delete-orphan")


class InvoiceLineItem(Base):
    """Individual line item on an invoice."""
    __tablename__ = "invoice_line_items"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    invoice_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("invoices.id"), nullable=False, index=True)
    description: Mapped[str] = mapped_column(String(500), nullable=False)
    quantity: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    unit_price: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False)

    # GST/HSN — all nullable/zero-default so pre-GST invoices keep working
    # unchanged (an unset gst_rate reads as 0%/exempt). Computed once at
    # create time (routers/billing.py's _gst_split()) and stored rather than
    # recomputed later, so a GST filing report always reflects what was
    # actually charged even if the clinic's registered state changes after.
    hsn_code: Mapped[str | None] = mapped_column(String(20), nullable=True)
    gst_rate: Mapped[float] = mapped_column(Numeric(5, 2), nullable=False, default=0)
    taxable_value: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False, default=0)
    cgst_amount: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False, default=0)
    sgst_amount: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False, default=0)
    igst_amount: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False, default=0)

    invoice = relationship("InvoiceRecord", back_populates="line_items")


# ---------------------------------------------------------------------------
# Reports
# ---------------------------------------------------------------------------

class ReportRecord(Base):
    """Lab/diagnostic report with file storage metadata."""
    __tablename__ = "reports"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    visit_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("visits.id"), nullable=True)
    report_type: Mapped[str] = mapped_column(String(100), nullable=False, default="general")
    title: Mapped[str] = mapped_column(String(500), nullable=False)
    file_path: Mapped[str | None] = mapped_column(String(1000), nullable=True)  # server-side path
    file_name: Mapped[str | None] = mapped_column(String(500), nullable=True)
    file_size: Mapped[int | None] = mapped_column(Integer, nullable=True)
    mime_type: Mapped[str | None] = mapped_column(String(100), nullable=True)
    is_deleted: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    uploaded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    uploaded_by: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=True)


# ---------------------------------------------------------------------------
# Reminders
# ---------------------------------------------------------------------------

class Reminder(Base):
    """Patient reminders for follow-ups, medications, appointments, lab tests."""
    __tablename__ = "reminders"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    created_by: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False)
    reminder_type: Mapped[str] = mapped_column(String(50), nullable=False, default="custom")  # follow_up | medication | appointment | lab_test | custom
    title: Mapped[str] = mapped_column(String(500), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    due_date: Mapped[date] = mapped_column(Date, nullable=False)
    status: Mapped[str] = mapped_column(String(30), nullable=False, default="pending")  # pending | completed | dismissed
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


# ---------------------------------------------------------------------------
# Doctor Slot Management
# ---------------------------------------------------------------------------

class DoctorSlot(Base):
    """Recurring weekly slot template for a doctor."""
    __tablename__ = "doctor_slots"
    __table_args__ = (UniqueConstraint("doctor_id", "day_of_week", "start_time", name="uq_doctor_day_time"),)

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    doctor_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False, index=True)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    day_of_week: Mapped[int] = mapped_column(Integer, nullable=False)  # 0=Monday ... 6=Sunday
    start_time: Mapped[str] = mapped_column(String(10), nullable=False)  # "09:00"
    end_time: Mapped[str] = mapped_column(String(10), nullable=False)    # "09:30"
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)


class SlotOverride(Base):
    """Date-specific override for a doctor's availability (holiday, extended hours)."""
    __tablename__ = "slot_overrides"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    doctor_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False, index=True)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    override_date: Mapped[date] = mapped_column(Date, nullable=False)
    is_available: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)  # False = holiday/off
    start_time: Mapped[str | None] = mapped_column(String(10), nullable=True)  # override start time
    end_time: Mapped[str | None] = mapped_column(String(10), nullable=True)    # override end time
    reason: Mapped[str | None] = mapped_column(String(500), nullable=True)


# ---------------------------------------------------------------------------
# Clinical Safety
# ---------------------------------------------------------------------------

class PatientAllergy(Base):
    """Known allergies for a patient."""
    __tablename__ = "patient_allergies"
    __table_args__ = (UniqueConstraint("patient_id", "allergen", name="uq_patient_allergen"),)

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    allergen: Mapped[str] = mapped_column(String(500), nullable=False)
    reaction: Mapped[str | None] = mapped_column(String(500), nullable=True)  # e.g. "rash", "anaphylaxis"
    severity: Mapped[str] = mapped_column(String(30), nullable=False, default="unknown")  # mild | moderate | severe | unknown
    recorded_by: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=True)
    recorded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


# ---------------------------------------------------------------------------
# Audit Log
# ---------------------------------------------------------------------------

class AuditLog(Base):
    """Server-side audit trail for all mutations."""
    __tablename__ = "audit_logs"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    staff_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False, index=True)
    action: Mapped[str] = mapped_column(String(100), nullable=False)  # e.g. "create_prescription", "sign_prescription"
    entity_type: Mapped[str] = mapped_column(String(100), nullable=False)  # e.g. "prescription", "invoice"
    entity_id: Mapped[str | None] = mapped_column(String(50), nullable=True)
    details: Mapped[dict] = mapped_column(JSON, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


# ---------------------------------------------------------------------------
# Patient-Centric Features Architecture
# ---------------------------------------------------------------------------

class ConsentLog(Base):
    """Tracks patient consent for data sharing and procedures."""
    __tablename__ = "consent_logs"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    consent_type: Mapped[str] = mapped_column(String(100), nullable=False) # e.g., "data_share", "teleconsult"
    status: Mapped[str] = mapped_column(String(50), nullable=False) # "granted", "revoked"
    granted_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    artifact_ref: Mapped[str | None] = mapped_column(String(200), nullable=True)


class PatientRelation(Base):
    """Mapping for Family / Proxy accounts."""
    __tablename__ = "patient_relations"
    __table_args__ = (UniqueConstraint("primary_patient_id", "proxy_patient_id", name="uq_patient_relation"),)

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    primary_patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    proxy_patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    relationship_type: Mapped[str] = mapped_column(String(50), nullable=False) # "parent", "spouse", "child"
    access_level: Mapped[str] = mapped_column(String(50), nullable=False, default="full") # "full", "read_only"


class TeleconsultSession(Base):
    """Tracks teleconsultation chats / video calls."""
    __tablename__ = "teleconsult_sessions"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    doctor_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False, index=True)
    appointment_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("appointments.id"), nullable=True)
    status: Mapped[str] = mapped_column(String(50), nullable=False, default="scheduled") # "scheduled", "active", "completed"
    meeting_link: Mapped[str | None] = mapped_column(String(500), nullable=True)
    started_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    ended_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class NotificationMessage(Base):
    """Push notifications / feeds for patients."""
    __tablename__ = "notification_messages"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    title: Mapped[str] = mapped_column(String(200), nullable=False)
    body: Mapped[str] = mapped_column(Text, nullable=False)
    is_read: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)



# ---------------------------------------------------------------------------
# Auth / Sessions Security
# ---------------------------------------------------------------------------

class OtpChallenge(Base):
    """Tracks OTP requests, retries, and lockouts."""
    __tablename__ = "otp_challenges"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    phone: Mapped[str] = mapped_column(String(20), nullable=False, index=True)
    purpose: Mapped[str] = mapped_column(String(50), nullable=False) # e.g. "login", "register"
    code_hash: Mapped[str] = mapped_column(String(128), nullable=False)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    attempts: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    consumed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


class RefreshToken(Base):
    """Active refresh tokens for users."""
    __tablename__ = "refresh_tokens"
    
    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), nullable=False, index=True)
    user_type: Mapped[str] = mapped_column(String(50), nullable=False) # "staff" or "patient"
    token_hash: Mapped[str] = mapped_column(String(255), nullable=False, unique=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


class TokenBlacklist(Base):
    """Tracks revoked JWT tokens (JTIs)."""
    __tablename__ = "token_blacklist"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    jti: Mapped[str] = mapped_column(String(64), nullable=False, unique=True, index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    revoked_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


class ProcessedStripeEvent(Base):
    """Idempotency ledger for Stripe webhook deliveries.

    Each Stripe event id is recorded exactly once. A redelivery with the same id
    is detected via the primary key (or trips it on a concurrent insert) and is
    skipped, so a payment is never reconciled onto an invoice twice.
    """
    __tablename__ = "processed_stripe_events"

    event_id: Mapped[str] = mapped_column(String(255), primary_key=True)
    type: Mapped[str] = mapped_column(String(100), nullable=False)
    received_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
