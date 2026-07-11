"""Pharmacy inventory + FEFO dispensing router, mounted at /v1/pharmacy.

Stock is tracked per batch/lot (``StockBatch``) so expiry and FEFO
(first-expiry-first-out) consumption are exact; a dispense atomically
decrements each batch it draws from via a conditional ``UPDATE`` guarded on
``quantity >= requested`` — the same pattern as ambulance.py's assign race
guard — so two concurrent dispenses can never oversell the same batch.
"""
from __future__ import annotations

import logging
from datetime import date, timedelta
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..gst import build_invoice_line, line_total
from ..models import Clinic, ClinicStaff, InvoiceRecord, Patient, PrescriptionOrder
from ..permissions import require_permission
from ..pharmacy_models import DispenseLine, DispenseRecord, PharmacyItem, StockBatch
from ..pharmacy_schemas import (
    DispenseLineResponse,
    DispenseRequest,
    DispenseResponse,
    ExpiringBatch,
    LowStockItem,
    PharmacyItemCreate,
    PharmacyItemResponse,
    PharmacyItemUpdate,
    StockBatchResponse,
    StockReceiveRequest,
)
from ..sms import SmsSender, get_sms_sender

router = APIRouter()
logger = logging.getLogger(__name__)

# Default lookahead window for the near-expiry visibility endpoint.
DEFAULT_EXPIRY_WINDOW_DAYS = 30


async def _total_stock(db: AsyncSession, pharmacy_item_id: UUID) -> int:
    total = (
        await db.execute(
            select(func.coalesce(func.sum(StockBatch.quantity), 0)).filter(
                StockBatch.pharmacy_item_id == pharmacy_item_id
            )
        )
    ).scalar()
    return int(total or 0)


def _item_response(item: PharmacyItem, total_stock: int) -> PharmacyItemResponse:
    base = PharmacyItemResponse.model_validate(item).model_dump(exclude={"total_stock"})
    return PharmacyItemResponse(**base, total_stock=total_stock)


async def _get_item_or_404(db: AsyncSession, item_id: UUID, clinic_id: UUID) -> PharmacyItem:
    item = (
        (await db.execute(select(PharmacyItem).filter(
            PharmacyItem.id == item_id, PharmacyItem.clinic_id == clinic_id
        ))).scalars().first()
    )
    if not item:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Pharmacy item not found")
    return item


@router.post("/items", response_model=PharmacyItemResponse, status_code=status.HTTP_201_CREATED)
async def create_item(
    payload: PharmacyItemCreate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_pharmacy")),
    db: AsyncSession = Depends(get_db),
):
    item = PharmacyItem(clinic_id=current_user.clinic_id, **payload.model_dump())
    db.add(item)
    await db.commit()
    await db.refresh(item)
    return _item_response(item, total_stock=0)


@router.get("/items", response_model=list[PharmacyItemResponse])
async def list_items(
    active_only: bool = Query(default=True),
    current_user: ClinicStaff = Depends(require_permission("can_manage_pharmacy")),
    db: AsyncSession = Depends(get_db),
):
    query = select(PharmacyItem).filter(PharmacyItem.clinic_id == current_user.clinic_id)
    if active_only:
        query = query.filter(PharmacyItem.is_active.is_(True))
    items = (await db.execute(query.order_by(PharmacyItem.name))).scalars().all()
    return [_item_response(item, await _total_stock(db, item.id)) for item in items]


@router.get("/items/{item_id}", response_model=PharmacyItemResponse)
async def get_item(
    item_id: UUID,
    current_user: ClinicStaff = Depends(require_permission("can_manage_pharmacy")),
    db: AsyncSession = Depends(get_db),
):
    item = await _get_item_or_404(db, item_id, current_user.clinic_id)
    return _item_response(item, await _total_stock(db, item.id))


@router.patch("/items/{item_id}", response_model=PharmacyItemResponse)
async def update_item(
    item_id: UUID,
    payload: PharmacyItemUpdate,
    current_user: ClinicStaff = Depends(require_permission("can_manage_pharmacy")),
    db: AsyncSession = Depends(get_db),
):
    item = await _get_item_or_404(db, item_id, current_user.clinic_id)
    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(item, field, value)
    await db.commit()
    await db.refresh(item)
    return _item_response(item, await _total_stock(db, item.id))


@router.post("/stock/receive", response_model=StockBatchResponse, status_code=status.HTTP_201_CREATED)
async def receive_stock(
    payload: StockReceiveRequest,
    current_user: ClinicStaff = Depends(require_permission("can_manage_pharmacy")),
    db: AsyncSession = Depends(get_db),
):
    """Receive stock into a batch. Re-receiving the same (item, batch_no)
    tops up that batch's quantity rather than creating a duplicate row."""
    item = await _get_item_or_404(db, payload.pharmacy_item_id, current_user.clinic_id)

    existing = (
        (await db.execute(select(StockBatch).filter(
            StockBatch.pharmacy_item_id == item.id, StockBatch.batch_no == payload.batch_no
        ))).scalars().first()
    )
    if existing:
        if existing.expiry_date != payload.expiry_date:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Batch number already exists with a different expiry date.",
            )
        existing.quantity += payload.quantity
        if payload.purchase_price is not None:
            existing.purchase_price = payload.purchase_price
        batch = existing
    else:
        batch = StockBatch(
            pharmacy_item_id=item.id,
            batch_no=payload.batch_no,
            expiry_date=payload.expiry_date,
            quantity=payload.quantity,
            purchase_price=payload.purchase_price,
        )
        db.add(batch)

    await db.commit()
    await db.refresh(batch)
    return batch


@router.get("/stock/batches", response_model=list[StockBatchResponse])
async def list_batches(
    pharmacy_item_id: UUID = Query(...),
    current_user: ClinicStaff = Depends(require_permission("can_manage_pharmacy")),
    db: AsyncSession = Depends(get_db),
):
    await _get_item_or_404(db, pharmacy_item_id, current_user.clinic_id)
    batches = (
        (await db.execute(
            select(StockBatch)
            .filter(StockBatch.pharmacy_item_id == pharmacy_item_id)
            .order_by(StockBatch.expiry_date.asc())
        )).scalars().all()
    )
    return batches


@router.get("/stock/low", response_model=list[LowStockItem])
async def low_stock(
    current_user: ClinicStaff = Depends(require_permission("can_manage_pharmacy")),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.execute(
            select(
                PharmacyItem.id,
                PharmacyItem.name,
                PharmacyItem.reorder_level,
                func.coalesce(func.sum(StockBatch.quantity), 0),
            )
            .outerjoin(StockBatch, StockBatch.pharmacy_item_id == PharmacyItem.id)
            .filter(PharmacyItem.clinic_id == current_user.clinic_id, PharmacyItem.is_active.is_(True))
            .group_by(PharmacyItem.id, PharmacyItem.name, PharmacyItem.reorder_level)
            .having(func.coalesce(func.sum(StockBatch.quantity), 0) <= PharmacyItem.reorder_level)
        )
    ).all()
    return [
        LowStockItem(pharmacy_item_id=pid, name=name, total_stock=int(total), reorder_level=reorder)
        for pid, name, reorder, total in rows
    ]


@router.get("/stock/expiring", response_model=list[ExpiringBatch])
async def expiring_stock(
    days: int = Query(default=DEFAULT_EXPIRY_WINDOW_DAYS, ge=1, le=365),
    current_user: ClinicStaff = Depends(require_permission("can_manage_pharmacy")),
    db: AsyncSession = Depends(get_db),
):
    cutoff = date.today() + timedelta(days=days)
    rows = (
        await db.execute(
            select(StockBatch, PharmacyItem.name)
            .join(PharmacyItem, StockBatch.pharmacy_item_id == PharmacyItem.id)
            .filter(
                PharmacyItem.clinic_id == current_user.clinic_id,
                StockBatch.quantity > 0,
                StockBatch.expiry_date <= cutoff,
            )
            .order_by(StockBatch.expiry_date.asc())
        )
    ).all()
    return [
        ExpiringBatch(
            stock_batch_id=batch.id,
            pharmacy_item_id=batch.pharmacy_item_id,
            item_name=name,
            batch_no=batch.batch_no,
            expiry_date=batch.expiry_date,
            quantity=batch.quantity,
        )
        for batch, name in rows
    ]


async def _consume_fefo(
    db: AsyncSession, pharmacy_item: PharmacyItem, quantity_needed: int
) -> list[tuple[StockBatch, int]]:
    """Consumes ``quantity_needed`` units of ``pharmacy_item`` from its
    batches, earliest-expiry-first. Each batch is decremented via an atomic
    conditional UPDATE so a losing concurrent dispense simply moves on to the
    next batch (or 409s) instead of overselling. Raises 409 if the item's
    non-expired stock can't cover the request."""
    today = date.today()
    candidates = (
        (await db.execute(
            select(StockBatch)
            .filter(
                StockBatch.pharmacy_item_id == pharmacy_item.id,
                StockBatch.expiry_date >= today,
                StockBatch.quantity > 0,
            )
            .order_by(StockBatch.expiry_date.asc())
        )).scalars().all()
    )

    remaining = quantity_needed
    taken: list[tuple[StockBatch, int]] = []
    for batch in candidates:
        if remaining <= 0:
            break
        take = min(batch.quantity, remaining)
        claim = await db.execute(
            update(StockBatch)
            .where(StockBatch.id == batch.id, StockBatch.quantity >= take)
            .values(quantity=StockBatch.quantity - take)
            .execution_options(synchronize_session=False)
        )
        if claim.rowcount == 0:
            # Lost the race on this batch to a concurrent dispense; move on
            # rather than retry it (its remaining quantity, if any, is
            # already spoken for by whoever won).
            continue
        taken.append((batch, take))
        remaining -= take

    if remaining > 0:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Not enough stock for '{pharmacy_item.name}' (short by {remaining}).",
        )
    return taken


async def _alert_low_stock(
    item: PharmacyItem,
    clinic_id: UUID,
    sms_sender: SmsSender,
    db: AsyncSession,
) -> None:
    """Best-effort low-stock ping to the clinic's Owner/Admin staff.

    Reuses the messaging-channel abstraction (sms.py) the patient-facing
    notify() layer is built on, but targets staff phone numbers directly —
    NotificationMessage/notify() are patient-shaped (require a patient_id)
    and have no staff-alert concept to hook into. Never raises: a failed
    alert must never roll back an already-committed dispense.
    """
    try:
        admins = (
            (await db.execute(select(ClinicStaff).filter(
                ClinicStaff.clinic_id == clinic_id, ClinicStaff.role.in_(("Owner", "Admin"))
            ))).scalars().all()
        )
        total_stock = await _total_stock(db, item.id)
        logger.info("Low stock: '%s' is at %d (reorder level %d)", item.name, total_stock, item.reorder_level)
        for admin in admins:
            try:
                await sms_sender.send_template(
                    admin.phone, "pharmacy_low_stock",
                    {"item_name": item.name, "quantity": str(total_stock)},
                )
            except Exception:  # pragma: no cover - best-effort alert
                logger.exception("Low-stock alert failed for staff=%s item=%s", admin.id, item.id)
    except Exception:  # pragma: no cover - alerting must never break a dispense
        logger.exception("Low-stock alert pipeline failed for item=%s", item.id)


@router.post("/dispense", response_model=DispenseResponse, status_code=status.HTTP_201_CREATED)
async def dispense(
    payload: DispenseRequest,
    current_user: ClinicStaff = Depends(require_permission("can_manage_pharmacy")),
    db: AsyncSession = Depends(get_db),
    sms_sender: SmsSender = Depends(get_sms_sender),
):
    """Dispense against a signed prescription order: FEFO-consume stock for
    each requested line, record the dispense, flip the order to dispensed,
    and optionally raise a pharmacy invoice with GST computed per line."""
    if not payload.lines:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="At least one line is required.")

    order = (
        (await db.execute(select(PrescriptionOrder).filter(
            PrescriptionOrder.id == payload.prescription_order_id,
            PrescriptionOrder.clinic_id == current_user.clinic_id,
        ))).scalars().first()
    )
    if not order:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Prescription order not found")
    if order.status not in ("signed", "sent_to_pharmacy"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Prescription must be signed or sent to pharmacy before dispensing.",
        )

    record = DispenseRecord(
        clinic_id=current_user.clinic_id,
        prescription_order_id=order.id,
        patient_id=order.patient_id,
        dispensed_by=current_user.id,
        notes=payload.notes,
    )
    db.add(record)
    await db.flush()

    response_lines: list[DispenseLineResponse] = []
    invoice_inputs: list[tuple[PharmacyItem, int, float]] = []
    low_stock_items: list[PharmacyItem] = []

    for line_req in payload.lines:
        item = await _get_item_or_404(db, line_req.pharmacy_item_id, current_user.clinic_id)
        taken = await _consume_fefo(db, item, line_req.quantity)
        for batch, qty in taken:
            db.add(DispenseLine(
                dispense_record_id=record.id,
                pharmacy_item_id=item.id,
                stock_batch_id=batch.id,
                quantity=qty,
                unit_price=item.sale_price,
            ))
            response_lines.append(DispenseLineResponse(
                pharmacy_item_id=item.id,
                stock_batch_id=batch.id,
                batch_no=batch.batch_no,
                quantity=qty,
                unit_price=item.sale_price,
            ))
        invoice_inputs.append((item, line_req.quantity, item.sale_price))

        if await _total_stock(db, item.id) <= item.reorder_level:
            low_stock_items.append(item)

    order.status = "dispensed"
    order.pharmacy_status = "dispensed"

    invoice_id = None
    if payload.create_invoice:
        patient = (await db.execute(select(Patient).filter(Patient.id == order.patient_id))).scalars().first()
        clinic = (await db.execute(select(Clinic).filter(Clinic.id == current_user.clinic_id))).scalars().first()
        invoice = InvoiceRecord(
            clinic_id=current_user.clinic_id,
            patient_id=order.patient_id,
            visit_id=order.visit_id,
            total_amount=0.0,
            paid_amount=0.0,
            status="issued",
            notes=f"Pharmacy dispense for prescription {order.id}",
        )
        db.add(invoice)
        await db.flush()

        total = 0.0
        for item, quantity, unit_price in invoice_inputs:
            line = build_invoice_line(
                invoice_id=invoice.id,
                description=item.name,
                quantity=quantity,
                unit_price=unit_price,
                hsn_code=item.hsn_code,
                gst_rate=item.gst_rate,
                clinic_state=clinic.state if clinic else None,
                patient_state=patient.state if patient else None,
            )
            db.add(line)
            total += line_total(line)
        invoice.total_amount = total
        record.invoice_id = invoice.id
        invoice_id = invoice.id

    await db.commit()

    for item in low_stock_items:
        await _alert_low_stock(item, current_user.clinic_id, sms_sender, db)

    await db.refresh(record)
    return DispenseResponse(
        id=record.id,
        clinic_id=record.clinic_id,
        prescription_order_id=record.prescription_order_id,
        patient_id=record.patient_id,
        dispensed_by=record.dispensed_by,
        invoice_id=invoice_id,
        dispensed_at=record.dispensed_at,
        notes=record.notes,
        lines=response_lines,
    )
