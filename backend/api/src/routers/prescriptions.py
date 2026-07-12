"""Prescriptions router — full e-prescription lifecycle.

Lifecycle: draft → signed → sent_to_pharmacy → dispensed
Supports versioning, content-hash signing, and pharmacy handoff.
"""
from __future__ import annotations

import hashlib
import json
import os
from collections import Counter
from datetime import datetime
from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response, status
from sqlalchemy.ext.asyncio import AsyncSession

from ..audit import log_audit
from ..database import get_db
from ..security import as_uuid, get_current_user_token, get_current_staff_user, limiter
from ..hospital_models import Branch, HospitalOrganization
from ..models import (
    Clinic,
    ClinicStaff,
    DoctorFavoriteMedicine,
    Patient,
    PrescriptionItem,
    PrescriptionOrder,
    PrescriptionTemplate,
    Visit,
)
from ..permissions import require_permission
from ..prescription_pdf import build_prescription_pdf
from ..schemas import (
    DosageOptionsResponse,
    FavoriteMedicineCreate,
    FavoriteMedicineResponse,
    FrequentMedicineResponse,
    PrescriptionOrderCreate,
    PrescriptionOrderResponse,
    PrescriptionTemplateCreate,
    PrescriptionTemplateItemSchema,
    PrescriptionTemplateResponse,
    PrescriptionTemplateUpdate,
)
from sqlalchemy import select
from sqlalchemy.orm import selectinload

router = APIRouter()

# Controlled vocabularies for the structured dosage builder (Task 2). Kept as
# plain constants (not a DB-backed enum) so PrescriptionItem columns stay
# free-text strings — the client drives selection via chips/pickers, but any
# value (including ones typed outside this list) still round-trips fine.
FREQUENCY_OPTIONS = ["OD", "BD", "TDS", "QID", "HS", "SOS", "Stat", "QOD", "Weekly"]
ROUTE_OPTIONS = ["Oral", "Topical", "Eye drop", "Ear drop", "IV", "IM", "SC", "Inhaled", "Sublingual", "Rectal", "Nasal"]
TIMING_OPTIONS = ["Before food", "After food", "With food", "Empty stomach", "Bedtime", "Anytime"]


def _compute_content_hash(items: list) -> str:
    """SHA-256 hash of the prescription items for tamper detection."""
    content = json.dumps(
        [
            {
                "medicine_name": item.medicine_name,
                "composition": item.composition,
                "dosage": item.dosage,
                "frequency": item.frequency,
                "duration": item.duration,
                "route": item.route,
                "timing": item.timing,
                "quantity": item.quantity,
                "instructions": item.instructions,
            }
            for item in items
        ],
        sort_keys=True,
    )
    return hashlib.sha256(content.encode("utf-8")).hexdigest()


async def _ensure_order_exists(
    db: AsyncSession, order_id: UUID, clinic_id: UUID
) -> PrescriptionOrder:
    order = (
        (await db.execute(select(PrescriptionOrder).options(selectinload(PrescriptionOrder.items))
        .filter(PrescriptionOrder.id == order_id, PrescriptionOrder.clinic_id == clinic_id))).scalars().first()
    )
    if not order:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Prescription order not found")
    return order


# ── CRUD ────────────────────────────────────────────────────────────────────


@router.post(
    "/",
    response_model=PrescriptionOrderResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_prescription(
    payload: PrescriptionOrderCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    payload.clinic_id = current_user.clinic_id
    """Create a new prescription order (status=draft)."""
    # Validate patient belongs to clinic
    if not (await db.execute(select(Patient).filter(Patient.id == payload.patient_id, Patient.clinic_id == payload.clinic_id))).scalars().first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
    if not (await db.execute(select(Visit).filter(Visit.id == payload.visit_id, Visit.clinic_id == payload.clinic_id))).scalars().first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Visit not found")

    order = PrescriptionOrder(
        clinic_id=payload.clinic_id,
        visit_id=payload.visit_id,
        patient_id=payload.patient_id,
        doctor_id=payload.doctor_id,
        instructions=payload.instructions,
        status="draft",
        version=1,
    )
    db.add(order)
    await db.flush()

    for item_data in payload.items:
        item = PrescriptionItem(
            order_id=order.id,
            medicine_name=item_data.medicine_name,
            composition=item_data.composition,
            dosage=item_data.dosage,
            frequency=item_data.frequency,
            duration=item_data.duration,
            route=item_data.route,
            timing=item_data.timing,
            quantity=item_data.quantity,
            instructions=item_data.instructions,
        )
        db.add(item)

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=payload.clinic_id,
        action="create_prescription",
        entity_type="prescription",
        entity_id=order.id,
        details={"patient_id": str(payload.patient_id), "item_count": len(payload.items)},
    )
    await db.commit()
    # A bare db.refresh() doesn't eager-load relationships, and
    # PrescriptionOrderResponse serializes items — lazily loading it here would
    # hit the DB outside an async context and crash. Re-fetch with the same
    # eager load _ensure_order_exists uses.
    return await _ensure_order_exists(db, order.id, payload.clinic_id)


@router.get("/", response_model=list[PrescriptionOrderResponse])
async def list_prescriptions(
    patient_id: Optional[UUID] = Query(default=None),
    visit_id: Optional[UUID] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """List prescription orders with optional filters."""
    clinic_id = as_uuid(token.get("clinic_id"))
    query = select(PrescriptionOrder).options(selectinload(PrescriptionOrder.items)).filter(PrescriptionOrder.clinic_id == clinic_id)
    if token.get("sub_type") == "patient":
        query = query.filter(PrescriptionOrder.patient_id == as_uuid(token.get("sub")))
    if patient_id:
        query = query.filter(PrescriptionOrder.patient_id == patient_id)
    if visit_id:
        query = query.filter(PrescriptionOrder.visit_id == visit_id)
    if status_filter:
        query = query.filter(PrescriptionOrder.status == status_filter)
    query = query.order_by(PrescriptionOrder.created_at.desc(), PrescriptionOrder.id.asc())
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()


# ── Doctor prescribing profile: frequent meds + favorites ──────────────────
#
# NOTE: these fixed-path routes (/frequent, /favorites, /templates,
# /repeat-last, /dosage-options) are registered *before* the "/{order_id}"
# routes below on purpose. FastAPI/Starlette match routes in registration
# order, and a bare UUID path parameter with no extra validation still
# "matches" a single path segment at the routing layer (it only 422s once
# Pydantic tries to parse it) — so if "/{order_id}" were registered first,
# a request to "/frequent" would be captured by it and fail UUID parsing
# instead of ever reaching the real handler below.


@router.get("/frequent", response_model=list[FrequentMedicineResponse])
async def get_frequent_medicines(
    doctor_id: Optional[UUID] = Query(default=None),
    limit: int = Query(default=10, ge=1, le=50),
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    """The doctor's most-prescribed medicines, derived from their own
    prescription history (clinic + doctor scoped), each with the doctor's
    modal (most common) dose/frequency/duration/route/timing/quantity for
    that drug — so picking one pre-fills their usual regimen."""
    target_doctor_id = doctor_id or current_user.id

    items = (
        (await db.execute(
            select(PrescriptionItem)
            .join(PrescriptionOrder, PrescriptionItem.order_id == PrescriptionOrder.id)
            .filter(
                PrescriptionOrder.clinic_id == current_user.clinic_id,
                PrescriptionOrder.doctor_id == target_doctor_id,
                PrescriptionOrder.status != "cancelled",
            )
        )).scalars().all()
    )

    by_medicine: dict[str, list[PrescriptionItem]] = {}
    for item in items:
        by_medicine.setdefault(item.medicine_name, []).append(item)

    results: list[FrequentMedicineResponse] = []
    for medicine_name, entries in by_medicine.items():
        regimen_counts = Counter(
            (e.composition, e.dosage, e.frequency, e.duration, e.route, e.timing, e.quantity, e.instructions)
            for e in entries
        )
        (composition, dosage, frequency, duration, route, timing, quantity, instructions), _ = (
            regimen_counts.most_common(1)[0]
        )
        results.append(
            FrequentMedicineResponse(
                medicine_name=medicine_name,
                composition=composition,
                dosage=dosage,
                frequency=frequency,
                duration=duration,
                route=route,
                timing=timing,
                quantity=quantity,
                instructions=instructions,
                use_count=len(entries),
            )
        )

    results.sort(key=lambda r: (-r.use_count, r.medicine_name.lower()))
    return results[:limit]


@router.post("/favorites", response_model=FavoriteMedicineResponse, status_code=status.HTTP_201_CREATED)
async def star_favorite_medicine(
    payload: FavoriteMedicineCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    """Star a medicine as a favorite. Starring the same medicine again updates
    its stored default regimen rather than creating a duplicate."""
    existing = (
        (await db.execute(select(DoctorFavoriteMedicine).filter(
            DoctorFavoriteMedicine.doctor_id == current_user.id,
            DoctorFavoriteMedicine.medicine_name == payload.medicine_name,
        ))).scalars().first()
    )
    if existing:
        existing.composition = payload.composition
        existing.dosage = payload.dosage
        existing.frequency = payload.frequency
        existing.duration = payload.duration
        existing.route = payload.route
        existing.timing = payload.timing
        existing.quantity = payload.quantity
        existing.instructions = payload.instructions
        favorite = existing
    else:
        favorite = DoctorFavoriteMedicine(
            clinic_id=current_user.clinic_id,
            doctor_id=current_user.id,
            medicine_name=payload.medicine_name,
            composition=payload.composition,
            dosage=payload.dosage,
            frequency=payload.frequency,
            duration=payload.duration,
            route=payload.route,
            timing=payload.timing,
            quantity=payload.quantity,
            instructions=payload.instructions,
        )
        db.add(favorite)
    await db.commit()
    await db.refresh(favorite)
    return favorite


@router.get("/favorites", response_model=list[FavoriteMedicineResponse])
async def list_favorite_medicines(
    doctor_id: Optional[UUID] = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    target_doctor_id = doctor_id or current_user.id
    favorites = (
        (await db.execute(select(DoctorFavoriteMedicine).filter(
            DoctorFavoriteMedicine.clinic_id == current_user.clinic_id,
            DoctorFavoriteMedicine.doctor_id == target_doctor_id,
        ).order_by(DoctorFavoriteMedicine.medicine_name.asc()))).scalars().all()
    )
    return favorites


@router.delete("/favorites/{favorite_id}", status_code=status.HTTP_204_NO_CONTENT)
async def unstar_favorite_medicine(
    favorite_id: UUID,
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    favorite = (
        (await db.execute(select(DoctorFavoriteMedicine).filter(
            DoctorFavoriteMedicine.id == favorite_id,
            DoctorFavoriteMedicine.clinic_id == current_user.clinic_id,
            DoctorFavoriteMedicine.doctor_id == current_user.id,
        ))).scalars().first()
    )
    if not favorite:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Favorite not found")
    await db.delete(favorite)
    await db.commit()


# ── Structured dosage vocab (Task 2) ────────────────────────────────────────


@router.get("/dosage-options", response_model=DosageOptionsResponse)
async def get_dosage_options(token: dict = Depends(get_current_user_token)):
    """Controlled vocabularies (frequency/route/timing) for the structured
    dosage builder. PrescriptionItem columns remain free-text — this just
    gives clients a canonical picker/chip vocab to drive the UI with."""
    return DosageOptionsResponse(frequency=FREQUENCY_OPTIONS, route=ROUTE_OPTIONS, timing=TIMING_OPTIONS)


# ── Prescription templates (Task 3) ─────────────────────────────────────────


def _template_items_to_json(items: list[PrescriptionTemplateItemSchema]) -> list[dict]:
    return [item.model_dump() for item in items]


@router.post("/templates", response_model=PrescriptionTemplateResponse, status_code=status.HTTP_201_CREATED)
async def create_prescription_template(
    payload: PrescriptionTemplateCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    template = PrescriptionTemplate(
        clinic_id=current_user.clinic_id,
        doctor_id=payload.doctor_id,
        name=payload.name,
        condition=payload.condition,
        items=_template_items_to_json(payload.items),
    )
    db.add(template)
    await db.commit()
    await db.refresh(template)
    return template


@router.get("/templates", response_model=list[PrescriptionTemplateResponse])
async def list_prescription_templates(
    doctor_id: Optional[UUID] = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    """Clinic-wide templates (doctor_id is null) plus this doctor's own
    personal templates."""
    target_doctor_id = doctor_id or current_user.id
    templates = (
        (await db.execute(select(PrescriptionTemplate).filter(
            PrescriptionTemplate.clinic_id == current_user.clinic_id,
            (PrescriptionTemplate.doctor_id == target_doctor_id) | (PrescriptionTemplate.doctor_id.is_(None)),
        ).order_by(PrescriptionTemplate.name.asc()))).scalars().all()
    )
    return templates


@router.patch("/templates/{template_id}", response_model=PrescriptionTemplateResponse)
async def update_prescription_template(
    template_id: UUID,
    payload: PrescriptionTemplateUpdate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    template = (
        (await db.execute(select(PrescriptionTemplate).filter(
            PrescriptionTemplate.id == template_id,
            PrescriptionTemplate.clinic_id == current_user.clinic_id,
        ))).scalars().first()
    )
    if not template:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Template not found")
    if payload.name is not None:
        template.name = payload.name
    if payload.condition is not None:
        template.condition = payload.condition
    if payload.items is not None:
        template.items = _template_items_to_json(payload.items)
    await db.commit()
    await db.refresh(template)
    return template


@router.delete("/templates/{template_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_prescription_template(
    template_id: UUID,
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    template = (
        (await db.execute(select(PrescriptionTemplate).filter(
            PrescriptionTemplate.id == template_id,
            PrescriptionTemplate.clinic_id == current_user.clinic_id,
        ))).scalars().first()
    )
    if not template:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Template not found")
    await db.delete(template)
    await db.commit()


@router.post("/templates/{template_id}/apply", response_model=PrescriptionOrderResponse, status_code=status.HTTP_201_CREATED)
async def apply_prescription_template(
    template_id: UUID,
    visit_id: UUID = Query(...),
    patient_id: UUID = Query(...),
    doctor_id: Optional[UUID] = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    """Apply a template to a visit: creates a draft prescription order
    pre-filled with the template's item defaults, for the doctor to
    review/edit/sign — never auto-signed."""
    template = (
        (await db.execute(select(PrescriptionTemplate).filter(
            PrescriptionTemplate.id == template_id,
            PrescriptionTemplate.clinic_id == current_user.clinic_id,
        ))).scalars().first()
    )
    if not template:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Template not found")

    if not (await db.execute(select(Patient).filter(Patient.id == patient_id, Patient.clinic_id == current_user.clinic_id))).scalars().first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
    if not (await db.execute(select(Visit).filter(Visit.id == visit_id, Visit.clinic_id == current_user.clinic_id))).scalars().first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Visit not found")

    order = PrescriptionOrder(
        clinic_id=current_user.clinic_id,
        visit_id=visit_id,
        patient_id=patient_id,
        doctor_id=doctor_id or current_user.id,
        status="draft",
        version=1,
    )
    db.add(order)
    await db.flush()

    for item_data in template.items or []:
        db.add(PrescriptionItem(
            order_id=order.id,
            medicine_name=item_data.get("medicine_name", ""),
            composition=item_data.get("composition"),
            dosage=item_data.get("dosage"),
            frequency=item_data.get("frequency"),
            duration=item_data.get("duration"),
            route=item_data.get("route"),
            timing=item_data.get("timing"),
            quantity=item_data.get("quantity"),
            instructions=item_data.get("instructions"),
        ))

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=current_user.clinic_id,
        action="apply_prescription_template",
        entity_type="prescription",
        entity_id=order.id,
        details={"template_id": str(template_id)},
    )
    await db.commit()
    return await _ensure_order_exists(db, order.id, current_user.clinic_id)


# ── Repeat last prescription (Task 3) ───────────────────────────────────────


@router.post("/repeat-last", response_model=PrescriptionOrderResponse, status_code=status.HTTP_201_CREATED)
async def repeat_last_prescription(
    patient_id: UUID = Query(...),
    visit_id: UUID = Query(..., description="Visit the cloned draft is attached to (today's visit)"),
    doctor_id: Optional[UUID] = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    """Clone the patient's most recent prescription order into a new draft —
    a one-tap chronic-care repeat. Always created as a draft for the doctor
    to review/edit/sign; never auto-signed."""
    if not (await db.execute(select(Patient).filter(Patient.id == patient_id, Patient.clinic_id == current_user.clinic_id))).scalars().first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
    if not (await db.execute(select(Visit).filter(Visit.id == visit_id, Visit.clinic_id == current_user.clinic_id))).scalars().first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Visit not found")

    last_order = (
        (await db.execute(
            select(PrescriptionOrder)
            .options(selectinload(PrescriptionOrder.items))
            .filter(
                PrescriptionOrder.clinic_id == current_user.clinic_id,
                PrescriptionOrder.patient_id == patient_id,
                PrescriptionOrder.status != "cancelled",
            )
            .order_by(PrescriptionOrder.created_at.desc())
        )).scalars().first()
    )
    if not last_order:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="This patient has no prior prescription to repeat")

    new_order = PrescriptionOrder(
        clinic_id=current_user.clinic_id,
        visit_id=visit_id,
        patient_id=patient_id,
        doctor_id=doctor_id or current_user.id,
        status="draft",
        version=1,
    )
    db.add(new_order)
    await db.flush()

    for item in last_order.items:
        db.add(PrescriptionItem(
            order_id=new_order.id,
            medicine_name=item.medicine_name,
            composition=item.composition,
            dosage=item.dosage,
            frequency=item.frequency,
            duration=item.duration,
            route=item.route,
            timing=item.timing,
            quantity=item.quantity,
            instructions=item.instructions,
        ))

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=current_user.clinic_id,
        action="repeat_last_prescription",
        entity_type="prescription",
        entity_id=new_order.id,
        details={"source_order_id": str(last_order.id)},
    )
    await db.commit()
    return await _ensure_order_exists(db, new_order.id, current_user.clinic_id)


@router.get("/{order_id}", response_model=PrescriptionOrderResponse)
async def get_prescription(
    order_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """Get a single prescription order with its items."""
    order = await _ensure_order_exists(db, order_id, as_uuid(token.get("clinic_id")))
    if token.get("sub_type") == "patient" and str(order.patient_id) != str(token.get("sub")):
        raise HTTPException(status_code=403, detail="Not authorized")
    return order


# ── Signing ─────────────────────────────────────────────────────────────────


@router.patch("/{order_id}/sign", response_model=PrescriptionOrderResponse)
async def sign_prescription(
    order_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    """Doctor signs a draft prescription.

    Sets signed_by, signed_at, and a content hash for tamper detection.
    Only doctors can sign prescriptions.
    """
    if current_user.role != "Doctor":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only doctors can sign prescriptions.",
        )

    actual_clinic_id = current_user.clinic_id
    order = await _ensure_order_exists(db, order_id, actual_clinic_id)
    if order.status != "draft":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Cannot sign a prescription in status '{order.status}'. Must be 'draft'.",
        )

    order.status = "signed"
    order.signed_by = current_user.id
    order.signed_at = datetime.utcnow()
    order.content_hash = _compute_content_hash(order.items)
    order.pharmacy_status = "pending"

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=current_user.clinic_id,
        action="sign_prescription",
        entity_type="prescription",
        entity_id=order.id,
        details={"content_hash": order.content_hash},
    )
    await db.commit()
    # A bare db.refresh() expires (and doesn't eager-reload) the items
    # relationship that PrescriptionOrderResponse serializes; lazily loading it
    # here would hit the DB outside an async context and crash. Re-fetch with
    # the same eager load _ensure_order_exists uses.
    return await _ensure_order_exists(db, order.id, actual_clinic_id)


# ── Versioning ──────────────────────────────────────────────────────────────


@router.post("/{order_id}/revise", response_model=PrescriptionOrderResponse, status_code=status.HTTP_201_CREATED)
async def revise_prescription(
    order_id: UUID,
    payload: PrescriptionOrderCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    """Create a revised version of a prescription.

    The original is marked as superseded (cancelled) and a new version is
    created with version = parent.version + 1.
    """
    parent = await _ensure_order_exists(db, order_id, current_user.clinic_id)
    payload.clinic_id = current_user.clinic_id

    # Mark parent as cancelled (superseded)
    parent.status = "cancelled"

    # Create new version
    new_order = PrescriptionOrder(
        clinic_id=payload.clinic_id,
        visit_id=payload.visit_id,
        patient_id=payload.patient_id,
        doctor_id=payload.doctor_id,
        instructions=payload.instructions,
        status="draft",
        version=parent.version + 1,
        parent_id=parent.id,
    )
    db.add(new_order)
    await db.flush()

    for item_data in payload.items:
        item = PrescriptionItem(
            order_id=new_order.id,
            medicine_name=item_data.medicine_name,
            composition=item_data.composition,
            dosage=item_data.dosage,
            frequency=item_data.frequency,
            duration=item_data.duration,
            route=item_data.route,
            timing=item_data.timing,
            quantity=item_data.quantity,
            instructions=item_data.instructions,
        )
        db.add(item)

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=current_user.clinic_id,
        action="revise_prescription",
        entity_type="prescription",
        entity_id=new_order.id,
        details={"parent_id": str(parent.id), "new_version": new_order.version},
    )
    await db.commit()
    # A bare db.refresh() expires (and doesn't eager-reload) the items
    # relationship that PrescriptionOrderResponse serializes; lazily loading it
    # here would hit the DB outside an async context and crash. Re-fetch with
    # the same eager load _ensure_order_exists uses.
    return await _ensure_order_exists(db, new_order.id, payload.clinic_id)


@router.get("/{order_id}/versions", response_model=list[PrescriptionOrderResponse])
async def list_prescription_versions(
    order_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """List all versions of a prescription (the full revision chain)."""
    actual_clinic_id = as_uuid(token.get("clinic_id"))
    # Walk up to find the root
    current = await _ensure_order_exists(db, order_id, actual_clinic_id)
    root_id = current.id
    while current.parent_id:
        current = await _ensure_order_exists(db, current.parent_id, actual_clinic_id)
        root_id = current.id

    # Walk down from the root collecting all versions
    versions = [current]
    children = (
        (await db.execute(select(PrescriptionOrder).options(selectinload(PrescriptionOrder.items))
        .filter(PrescriptionOrder.clinic_id == actual_clinic_id)
        .order_by(PrescriptionOrder.version.asc()))).scalars().all()
    )
    # Build a chain from parent_id relationships
    id_to_order = {o.id: o for o in children}
    chain = [id_to_order[root_id]] if root_id in id_to_order else [current]
    visited = {root_id}
    while True:
        found_child = False
        for o in children:
            if o.parent_id in visited and o.id not in visited:
                chain.append(o)
                visited.add(o.id)
                found_child = True
        if not found_child:
            break

    return chain


# ── Pharmacy handoff ────────────────────────────────────────────────────────


@router.patch("/{order_id}/resend", response_model=PrescriptionOrderResponse)
async def resend_to_pharmacy(
    order_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    """Re-send a signed prescription to the pharmacy."""
    actual_clinic_id = current_user.clinic_id
    order = await _ensure_order_exists(db, order_id, actual_clinic_id)
    if order.status not in ("signed", "sent_to_pharmacy"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Prescription must be signed before sending to pharmacy.",
        )

    order.pharmacy_status = "sent_to_pharmacy"
    order.status = "sent_to_pharmacy"

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=current_user.clinic_id,
        action="resend_to_pharmacy",
        entity_type="prescription",
        entity_id=order.id,
    )
    await db.commit()
    # A bare db.refresh() expires (and doesn't eager-reload) the items
    # relationship that PrescriptionOrderResponse serializes; lazily loading it
    # here would hit the DB outside an async context and crash. Re-fetch with
    # the same eager load _ensure_order_exists uses.
    return await _ensure_order_exists(db, order.id, actual_clinic_id)


@router.patch("/{order_id}/dispense", response_model=PrescriptionOrderResponse)
async def mark_dispensed(
    order_id: UUID,
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: AsyncSession = Depends(get_db),
):
    """Mark a prescription as dispensed by the pharmacy."""
    order = await _ensure_order_exists(db, order_id, current_user.clinic_id)
    if order.status not in ("signed", "sent_to_pharmacy"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Prescription must be signed or sent to pharmacy before marking dispensed.",
        )

    order.status = "dispensed"
    order.pharmacy_status = "dispensed"

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=current_user.clinic_id,
        action="dispense_prescription",
        entity_type="prescription",
        entity_id=order.id,
    )
    await db.commit()
    # A bare db.refresh() expires (and doesn't eager-reload) the items
    # relationship that PrescriptionOrderResponse serializes; lazily loading it
    # here would hit the DB outside an async context and crash. Re-fetch with
    # the same eager load _ensure_order_exists uses.
    return await _ensure_order_exists(db, order.id, current_user.clinic_id)


async def _resolve_letterhead(db: AsyncSession, clinic: Clinic) -> dict:
    """Branded-Rx letterhead fields: prefer a linked Branch/HospitalOrganization
    (multi-branch/hospital deployments) and fall back to the bare Clinic row
    (the common single-clinic doctor_register case, which has no Branch/Org)."""
    branch = (await db.execute(select(Branch).filter(Branch.clinic_id == clinic.id))).scalars().first()
    org = None
    if branch:
        org = (await db.execute(select(HospitalOrganization).filter(HospitalOrganization.id == branch.org_id))).scalars().first()
    name = (branch.name if branch else None) or (org.name if org else None) or clinic.name
    address = (branch.address if branch else None) or (org.address if org else None) or clinic.address
    logo_url = (org.logo_url if org else None) or clinic.logo_url
    return {"name": name, "address": address, "logo_url": logo_url}


@router.get("/{order_id}/download")
async def download_prescription(
    order_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """Returns a branded Rx PDF: clinic/doctor letterhead, structured Rx items,
    the signature/tamper-hash state, and a QR code linking to the public
    ``/verify`` endpoint."""
    order = await _ensure_order_exists(db, order_id, as_uuid(token.get("clinic_id")))
    if token.get("sub_type") == "patient" and str(order.patient_id) != str(token.get("sub")):
        raise HTTPException(status_code=403, detail="Not authorized")

    clinic = (await db.execute(select(Clinic).filter(Clinic.id == order.clinic_id))).scalars().first()
    doctor = (await db.execute(select(ClinicStaff).filter(ClinicStaff.id == order.doctor_id))).scalars().first()
    patient = (await db.execute(select(Patient).filter(Patient.id == order.patient_id))).scalars().first()
    letterhead = await _resolve_letterhead(db, clinic)
    doctor_permissions = (doctor.permissions if doctor else {}) or {}

    public_base_url = os.getenv("PUBLIC_API_URL", "http://localhost:8000").rstrip("/")
    verify_url = f"{public_base_url}/v1/prescriptions/{order.id}/verify"

    pdf_bytes = build_prescription_pdf(
        order=order,
        doctor_name=doctor.name if doctor else "Unknown",
        qualifications=doctor_permissions.get("qualifications"),
        specialization=doctor_permissions.get("specialization"),
        registration_number=doctor_permissions.get("registration_number"),
        clinic_name=letterhead["name"],
        clinic_address=letterhead["address"],
        logo_url=letterhead["logo_url"],
        patient_name=patient.name if patient else "Unknown",
        patient_phone=patient.phone if patient else None,
        verify_url=verify_url,
    )
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": f'attachment; filename="prescription_{order.id}.pdf"'},
    )


@router.get("/{order_id}/verify")
@limiter.limit("10/minute")
async def verify_prescription(request: Request, order_id: UUID, db: AsyncSession = Depends(get_db)):
    """Public, unauthenticated integrity check for a prescription (what the Rx
    QR code links to). Deliberately returns no patient/medicine details — only
    non-clinical status/tamper metadata — so a pharmacist or patient can
    confirm a printed Rx is authentic without a clinic login. Safe because
    ``order_id`` is an unguessable random UUID and nothing PHI-bearing is
    exposed; re-derives the content hash to detect post-signing tampering.
    Rate-limited (unlike every other order-scoped route here, this one takes
    no auth token at all, so it's the one enumeration/abuse surface in this
    router that isn't already gated by a bearer token)."""
    order = (
        (await db.execute(select(PrescriptionOrder).options(selectinload(PrescriptionOrder.items))
        .filter(PrescriptionOrder.id == order_id))).scalars().first()
    )
    if not order:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Prescription not found")

    tamper_detected = False
    if order.content_hash:
        tamper_detected = _compute_content_hash(order.items) != order.content_hash

    return {
        "order_id": str(order.id),
        "status": order.status,
        "version": order.version,
        "signed": order.signed_at is not None,
        "signed_at": order.signed_at,
        "tamper_detected": tamper_detected,
    }
