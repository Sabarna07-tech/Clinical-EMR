"""Prescriptions router — full e-prescription lifecycle.

Lifecycle: draft → signed → sent_to_pharmacy → dispensed
Supports versioning, content-hash signing, and pharmacy handoff.
"""
from __future__ import annotations

import hashlib
import json
from datetime import datetime
from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.responses import HTMLResponse
from sqlalchemy.ext.asyncio import AsyncSession

from ..audit import log_audit
from ..database import get_db
from ..security import get_current_user_token, get_current_staff_user
from ..models import ClinicStaff, Patient, PrescriptionItem, PrescriptionOrder, Visit
from ..permissions import require_permission
from ..schemas import PrescriptionOrderCreate, PrescriptionOrderResponse
from sqlalchemy import select
from sqlalchemy.orm import selectinload

router = APIRouter()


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
    # Convert string UUIDs to UUID objects for SQLAlchemy filtering (the raw
    # string trips the UUID bind processor on SQLite); mirrors records.py.
    clinic_id = UUID(str(token.get("clinic_id")))
    query = select(PrescriptionOrder).options(selectinload(PrescriptionOrder.items)).filter(PrescriptionOrder.clinic_id == clinic_id)
    if token.get("sub_type") == "patient":
        query = query.filter(PrescriptionOrder.patient_id == UUID(str(token.get("sub"))))
    if patient_id:
        query = query.filter(PrescriptionOrder.patient_id == patient_id)
    if visit_id:
        query = query.filter(PrescriptionOrder.visit_id == visit_id)
    if status_filter:
        query = query.filter(PrescriptionOrder.status == status_filter)
    query = query.order_by(PrescriptionOrder.created_at.desc(), PrescriptionOrder.id.asc())
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()


@router.get("/{order_id}", response_model=PrescriptionOrderResponse)
async def get_prescription(
    order_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """Get a single prescription order with its items."""
    # Convert string UUID to UUID object for SQLAlchemy filtering (the raw
    # string trips the UUID bind processor on SQLite); mirrors records.py.
    order = await _ensure_order_exists(db, order_id, UUID(str(token.get("clinic_id"))))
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
    # Convert string UUID to UUID object for SQLAlchemy filtering (the raw
    # string trips the UUID bind processor on SQLite); mirrors records.py.
    actual_clinic_id = UUID(str(token.get("clinic_id")))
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


@router.get("/{order_id}/download", response_class=HTMLResponse)
async def download_prescription(
    order_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    """Returns a simple HTML/Text representation of the prescription for downloading/printing."""
    # Convert string UUID to UUID object for SQLAlchemy filtering (the raw
    # string trips the UUID bind processor on SQLite); mirrors records.py.
    order = await _ensure_order_exists(db, order_id, UUID(str(token.get("clinic_id"))))
    if token.get("sub_type") == "patient" and str(order.patient_id) != str(token.get("sub")):
        raise HTTPException(status_code=403, detail="Not authorized")
    
    html_content = f"""
    <html>
        <head>
            <title>Prescription #{order.id}</title>
            <style>
                body {{ font-family: sans-serif; padding: 20px; }}
                .header {{ border-bottom: 2px solid #ccc; padding-bottom: 10px; margin-bottom: 20px; }}
                .item {{ margin-bottom: 15px; padding: 10px; border: 1px solid #eee; border-radius: 5px; }}
            </style>
        </head>
        <body>
            <div class="header">
                <h2>Prescription Order</h2>
                <p><strong>Date:</strong> {order.created_at.strftime('%Y-%m-%d %H:%M')}</p>
                <p><strong>Status:</strong> {order.status.capitalize()}</p>
                <p><strong>Version:</strong> {order.version}</p>
                <p><strong>Instructions:</strong> {order.instructions or 'None'}</p>
            </div>
            <h3>Medicines</h3>
    """
    
    for item in order.items:
        html_content += f"""
            <div class="item">
                <h4>{item.medicine_name} ({item.composition or 'N/A'})</h4>
                <p><strong>Dosage:</strong> {item.dosage} | <strong>Freq:</strong> {item.frequency} | <strong>Duration:</strong> {item.duration}</p>
                <p><strong>Route:</strong> {item.route or 'Oral'}</p>
                <p><strong>Instructions:</strong> {item.instructions or 'None'}</p>
            </div>
        """
        
    html_content += """
        </body>
    </html>
    """
    
    return HTMLResponse(content=html_content)
