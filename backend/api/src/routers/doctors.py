"""Doctors router with real slot management.

Replaces fixed slot values with dynamic availability computed from:
  weekly template → apply overrides → subtract booked appointments
"""
from __future__ import annotations

from datetime import date as date_type
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from ..audit import log_audit
from ..database import get_db
from ..models import Appointment, ClinicStaff, DoctorSlot, SlotOverride
from ..permissions import require_permission
from sqlalchemy import select, update
from ..schemas import (
    AvailableSlotsResponse,
    DoctorSlotResponse,
    SlotOverrideCreate,
    SlotOverrideResponse,
    SlotResponse,
    StaffResponse,
    WeeklyScheduleCreate,
)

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


async def _ensure_doctor(db: AsyncSession, doctor_id: UUID, clinic_id: UUID) -> ClinicStaff:
    doctor = (
        (await db.execute(select(ClinicStaff)
        .filter(
            ClinicStaff.id == doctor_id,
            ClinicStaff.clinic_id == clinic_id,
            ClinicStaff.role == "Doctor",
        ))).scalars().first()
    )
    if not doctor:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Doctor not found")
    return doctor


# ── Doctor listing ──────────────────────────────────────────────────────────


@router.get("/", response_model=list[StaffResponse])
async def list_doctors(
    clinic_id: UUID = Query(...),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    db: AsyncSession = Depends(get_db),
):
    doctors = (
        (await db.execute(select(ClinicStaff)
        .filter(ClinicStaff.clinic_id == clinic_id, ClinicStaff.role == "Doctor")
        .order_by(ClinicStaff.name.asc(), ClinicStaff.id.asc())
        .offset(skip)
        .limit(limit))).scalars().all()
    )
    return [_as_staff_response(staff) for staff in doctors]


@router.get("/{doctor_id}", response_model=StaffResponse)
async def get_doctor(doctor_id: UUID, clinic_id: UUID = Query(...), db: AsyncSession = Depends(get_db)):
    doctor = await _ensure_doctor(db, doctor_id, clinic_id)
    return _as_staff_response(doctor)


# ── Dynamic slot availability ───────────────────────────────────────────────


@router.get("/{doctor_id}/slots", response_model=AvailableSlotsResponse)
async def get_doctor_slots(
    doctor_id: UUID,
    clinic_id: UUID = Query(...),
    target_date: str = Query(..., alias="date", description="Date in YYYY-MM-DD format"),
    db: AsyncSession = Depends(get_db),
):
    """Get available slots for a specific date.

    Computation: weekly template → apply date overrides → subtract booked appointments.
    """
    doctor = await _ensure_doctor(db, doctor_id, clinic_id)

    try:
        query_date = date_type.fromisoformat(target_date)
    except ValueError:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid date format. Use YYYY-MM-DD.",
        )

    day_of_week = query_date.weekday()  # 0=Monday

    # 1. Check for date-specific override
    override = (
        (await db.execute(select(SlotOverride)
        .filter(
            SlotOverride.doctor_id == doctor_id,
            SlotOverride.clinic_id == clinic_id,
            SlotOverride.override_date == query_date,
        ))).scalars().first()
    )

    is_override = False
    override_reason = None

    if override:
        is_override = True
        override_reason = override.reason
        if not override.is_available:
            # Doctor is off on this date
            return AvailableSlotsResponse(
                doctor_id=doctor_id,
                date=query_date,
                time_slots=[],
                is_override=True,
                override_reason=override.reason or "Unavailable",
            )
        # Use override times if provided, otherwise fall through to template
        if override.start_time and override.end_time:
            # Generate slots from override range (30-min intervals)
            template_slots = _generate_time_slots(override.start_time, override.end_time)
        else:
            template_slots = await _get_template_slots(db, doctor_id, clinic_id, day_of_week)
    else:
        # 2. Use weekly template
        template_slots = await _get_template_slots(db, doctor_id, clinic_id, day_of_week)

    # 3. Subtract already-booked appointments
    booked_times = {
        appt.appointment_time
        for appt in (await db.execute(select(Appointment)
        .filter(
            Appointment.doctor_id == doctor_id,
            Appointment.clinic_id == clinic_id,
            Appointment.appointment_date == query_date,
            Appointment.status.notin_(["cancelled", "rejected"]),
        ))).scalars().all()
    }

    available = [slot for slot in template_slots if slot not in booked_times]

    return AvailableSlotsResponse(
        doctor_id=doctor_id,
        date=query_date,
        time_slots=sorted(available),
        is_override=is_override,
        override_reason=override_reason,
    )


async def _get_template_slots(db: AsyncSession, doctor_id: UUID, clinic_id: UUID, day_of_week: int) -> list[str]:
    """Get slot start times from the weekly template."""
    slots = (
        (await db.execute(select(DoctorSlot)
        .filter(
            DoctorSlot.doctor_id == doctor_id,
            DoctorSlot.clinic_id == clinic_id,
            DoctorSlot.day_of_week == day_of_week,
            DoctorSlot.is_active.is_(True),
        )
        .order_by(DoctorSlot.start_time.asc()))).scalars().all()
    )
    return [s.start_time for s in slots]


def _generate_time_slots(start: str, end: str, interval_minutes: int = 30) -> list[str]:
    """Generate time slot list from a start-end range."""
    from datetime import datetime, timedelta

    fmt = "%H:%M"
    current = datetime.strptime(start, fmt)
    end_dt = datetime.strptime(end, fmt)
    delta = timedelta(minutes=interval_minutes)

    slots = []
    while current < end_dt:
        slots.append(current.strftime(fmt))
        current += delta
    return slots


# ── Schedule management ─────────────────────────────────────────────────────


@router.get("/{doctor_id}/schedule", response_model=list[DoctorSlotResponse])
async def get_weekly_schedule(
    doctor_id: UUID,
    clinic_id: UUID = Query(...),
    db: AsyncSession = Depends(get_db),
):
    """Get the full weekly schedule template for a doctor."""
    await _ensure_doctor(db, doctor_id, clinic_id)
    slots = (
        (await db.execute(select(DoctorSlot)
        .filter(
            DoctorSlot.doctor_id == doctor_id,
            DoctorSlot.clinic_id == clinic_id,
            DoctorSlot.is_active.is_(True),
        )
        .order_by(DoctorSlot.day_of_week.asc(), DoctorSlot.start_time.asc()))).scalars().all()
    )
    return slots


@router.post("/{doctor_id}/slots", response_model=list[DoctorSlotResponse], status_code=status.HTTP_201_CREATED)
async def set_weekly_schedule(
    doctor_id: UUID,
    payload: WeeklyScheduleCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: AsyncSession = Depends(get_db),
):
    """Set (replace) the recurring weekly schedule for a doctor.

    Deactivates existing slots and creates new ones.
    """
    doctor = await _ensure_doctor(db, doctor_id, payload.clinic_id)

    # Deactivate existing slots
    await db.execute(
        update(DoctorSlot)
        .where(
            DoctorSlot.doctor_id == doctor_id,
            DoctorSlot.clinic_id == payload.clinic_id,
        )
        .values(is_active=False)
    )

    new_slots = []
    for slot_data in payload.slots:
        slot = DoctorSlot(
            doctor_id=doctor_id,
            clinic_id=payload.clinic_id,
            day_of_week=slot_data.day_of_week,
            start_time=slot_data.start_time,
            end_time=slot_data.end_time,
            is_active=True,
        )
        db.add(slot)
        new_slots.append(slot)

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=payload.clinic_id,
        action="set_weekly_schedule",
        entity_type="doctor_slot",
        entity_id=doctor_id,
        details={"slot_count": len(payload.slots)},
    )
    await db.commit()
    for s in new_slots:
        await db.refresh(s)
    return new_slots


@router.post("/{doctor_id}/slots/override", response_model=SlotOverrideResponse, status_code=status.HTTP_201_CREATED)
async def create_slot_override(
    doctor_id: UUID,
    payload: SlotOverrideCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_appointments")),
    db: AsyncSession = Depends(get_db),
):
    """Add a date-specific override (holiday, extended hours)."""
    await _ensure_doctor(db, doctor_id, payload.clinic_id)

    # Remove existing override for this date if any
    existing = (
        (await db.execute(select(SlotOverride)
        .filter(
            SlotOverride.doctor_id == doctor_id,
            SlotOverride.clinic_id == payload.clinic_id,
            SlotOverride.override_date == payload.override_date,
        ))).scalars().first()
    )
    if existing:
        await db.delete(existing)
        await db.flush()

    override = SlotOverride(
        doctor_id=doctor_id,
        clinic_id=payload.clinic_id,
        override_date=payload.override_date,
        is_available=payload.is_available,
        start_time=payload.start_time,
        end_time=payload.end_time,
        reason=payload.reason,
    )
    db.add(override)

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=payload.clinic_id,
        action="create_slot_override",
        entity_type="slot_override",
        entity_id=doctor_id,
        details={
            "date": str(payload.override_date),
            "is_available": payload.is_available,
            "reason": payload.reason,
        },
    )
    await db.commit()
    await db.refresh(override)
    return override
