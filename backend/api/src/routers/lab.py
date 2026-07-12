"""Lab catalog, order lifecycle, and result capture endpoints."""
from __future__ import annotations

import re
from datetime import datetime
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from ..audit import log_audit
from ..database import get_db
from ..lab_models import LabOrder, LabOrderItem, LabResult, LabTestCatalog
from ..lab_schemas import LabOrderCreate, LabOrderResponse, LabResultsCreate, LabStatusUpdate, LabTestCreate, LabTestResponse, LabTestUpdate
from ..messaging import MessageChannel, get_whatsapp_sender
from ..models import ClinicStaff, InvoiceLineItem, InvoiceRecord, Patient, ReportRecord, Visit
from ..notify import notify
from ..permissions import require_permission
from ..security import as_uuid, get_current_user_token, verify_patient_access
from ..sms import SmsSender, get_sms_sender

router = APIRouter()
STATUSES = {"ordered", "sample_collected", "in_progress", "resulted", "verified", "cancelled"}
TRANSITIONS = {"ordered": {"sample_collected", "cancelled"}, "sample_collected": {"in_progress", "cancelled"}, "in_progress": {"resulted", "cancelled"}, "resulted": {"verified"}, "verified": set(), "cancelled": set()}


def result_flag(value: str | None, reference_range: str | None) -> str:
    """Use ``low-high`` ranges; 50% beyond a boundary is critical."""
    if not value or not reference_range: return "normal"
    try: number = float(re.search(r"[-+]?\d*\.?\d+", value).group())
    except (AttributeError, ValueError): return "normal"
    match = re.search(r"([-+]?\d*\.?\d+)\s*(?:-|–|to)\s*([-+]?\d*\.?\d+)", reference_range, re.I)
    if not match: return "normal"
    low, high = map(float, match.groups())
    if low > high: return "normal"
    if number < low: return "critical" if number <= low - max(abs(low) * .5, (high-low) * .5) else "low"
    if number > high: return "critical" if number >= high + max(abs(high) * .5, (high-low) * .5) else "high"
    return "normal"


async def _order(db: AsyncSession, order_id: UUID, clinic_id: UUID) -> LabOrder:
    order = (await db.execute(select(LabOrder).options(selectinload(LabOrder.items).selectinload(LabOrderItem.result)).where(LabOrder.id == order_id, LabOrder.clinic_id == clinic_id))).scalars().first()
    if not order: raise HTTPException(404, "Lab order not found")
    return order


async def _invoice(db: AsyncSession, order: LabOrder) -> None:
    if order.invoice_id:
        return
    invoice = InvoiceRecord(clinic_id=order.clinic_id, patient_id=order.patient_id, visit_id=order.visit_id, status="draft", total_amount=sum(float(i.price) for i in order.items), paid_amount=0, notes=f"Laboratory order {order.id}")
    db.add(invoice); await db.flush()
    for item in order.items: db.add(InvoiceLineItem(invoice_id=invoice.id, description=item.test_name, quantity=1, unit_price=item.price))
    order.invoice_id = invoice.id


@router.get("/catalog", response_model=list[LabTestResponse])
async def list_catalog(active_only: bool = True, skip: int = Query(0, ge=0), limit: int = Query(50, ge=1, le=100), token: dict = Depends(get_current_user_token), db: AsyncSession = Depends(get_db)):
    query = select(LabTestCatalog).where(LabTestCatalog.clinic_id == as_uuid(token.get("clinic_id")))
    if active_only: query = query.where(LabTestCatalog.is_active.is_(True))
    return (await db.execute(query.order_by(LabTestCatalog.name).offset(skip).limit(limit))).scalars().all()

@router.post("/catalog", response_model=LabTestResponse, status_code=status.HTTP_201_CREATED)
async def create_catalog(payload: LabTestCreate, current_user: ClinicStaff = Depends(require_permission("can_manage_lab_tests")), db: AsyncSession = Depends(get_db)):
    item = LabTestCatalog(clinic_id=current_user.clinic_id, **payload.model_dump()); db.add(item); await db.commit(); await db.refresh(item); return item

@router.patch("/catalog/{test_id}", response_model=LabTestResponse)
async def update_catalog(test_id: UUID, payload: LabTestUpdate, current_user: ClinicStaff = Depends(require_permission("can_manage_lab_tests")), db: AsyncSession = Depends(get_db)):
    item = (await db.execute(select(LabTestCatalog).where(LabTestCatalog.id == test_id, LabTestCatalog.clinic_id == current_user.clinic_id))).scalars().first()
    if not item: raise HTTPException(404, "Lab test not found")
    for key, value in payload.model_dump(exclude_unset=True).items(): setattr(item, key, value)
    await db.commit(); await db.refresh(item); return item

@router.post("/orders", response_model=LabOrderResponse, status_code=status.HTTP_201_CREATED)
async def create_order(payload: LabOrderCreate, current_user: ClinicStaff = Depends(require_permission("can_manage_lab_tests")), db: AsyncSession = Depends(get_db)):
    clinic_id = current_user.clinic_id
    if not (await db.execute(select(Patient).where(Patient.id == payload.patient_id, Patient.clinic_id == clinic_id))).scalars().first(): raise HTTPException(404, "Patient not found")
    if payload.visit_id and not (await db.execute(select(Visit).where(Visit.id == payload.visit_id, Visit.clinic_id == clinic_id, Visit.patient_id == payload.patient_id))).scalars().first(): raise HTTPException(404, "Visit not found")
    tests = (await db.execute(select(LabTestCatalog).where(LabTestCatalog.id.in_(payload.test_ids), LabTestCatalog.clinic_id == clinic_id, LabTestCatalog.is_active.is_(True)))).scalars().all()
    if len(tests) != len(set(payload.test_ids)): raise HTTPException(404, "One or more lab tests not found")
    if payload.priority not in {"routine", "urgent", "stat"}: raise HTTPException(422, "Invalid priority")
    order = LabOrder(clinic_id=clinic_id, patient_id=payload.patient_id, visit_id=payload.visit_id, ordered_by=current_user.id, priority=payload.priority, notes=payload.notes)
    db.add(order); await db.flush()
    for test in tests: db.add(LabOrderItem(order_id=order.id, test_id=test.id, test_name=test.name, price=test.price, reference_range=test.reference_range, unit=test.unit))
    await db.flush(); order = await _order(db, order.id, clinic_id)
    if payload.auto_invoice: await _invoice(db, order)
    await log_audit(db, staff_id=current_user.id, clinic_id=clinic_id, action="create_lab_order", entity_type="lab_order", entity_id=order.id, details={"test_count": len(tests)})
    await db.commit(); return await _order(db, order.id, clinic_id)

@router.get("/orders", response_model=list[LabOrderResponse])
async def list_orders(patient_id: UUID | None = None, visit_id: UUID | None = None, status_filter: str | None = Query(None, alias="status"), skip: int = Query(0, ge=0), limit: int = Query(50, ge=1, le=100), token: dict = Depends(get_current_user_token), db: AsyncSession = Depends(get_db)):
    clinic_id = as_uuid(token.get("clinic_id")); query = select(LabOrder).options(selectinload(LabOrder.items).selectinload(LabOrderItem.result)).where(LabOrder.clinic_id == clinic_id)
    if token.get("sub_type") == "patient": patient_id = as_uuid(token.get("sub"))
    if patient_id: query = query.where(LabOrder.patient_id == patient_id)
    if visit_id: query = query.where(LabOrder.visit_id == visit_id)
    if status_filter: query = query.where(LabOrder.status == status_filter)
    return (await db.execute(query.order_by(LabOrder.created_at.desc(), LabOrder.id.asc()).offset(skip).limit(limit))).scalars().all()

@router.get("/orders/{order_id}", response_model=LabOrderResponse)
async def get_order(order_id: UUID, token: dict = Depends(get_current_user_token), db: AsyncSession = Depends(get_db)):
    clinic_id = as_uuid(token.get("clinic_id")); order = await _order(db, order_id, clinic_id); verify_patient_access(token, order.patient_id, clinic_id); return order

@router.patch("/orders/{order_id}/status", response_model=LabOrderResponse)
async def change_status(order_id: UUID, payload: LabStatusUpdate, current_user: ClinicStaff = Depends(require_permission("can_manage_lab_tests")), db: AsyncSession = Depends(get_db), whatsapp_sender: MessageChannel = Depends(get_whatsapp_sender), sms_sender: SmsSender = Depends(get_sms_sender)):
    order = await _order(db, order_id, current_user.clinic_id)
    if payload.status not in STATUSES or payload.status not in TRANSITIONS[order.status]: raise HTTPException(400, f"Invalid transition from {order.status} to {payload.status}")
    if payload.status in {"resulted", "verified"} and not all(i.result for i in order.items): raise HTTPException(400, "All order items need results before completing the order")
    order.status = payload.status
    if payload.status in {"resulted", "verified"}:
        patient = (await db.execute(select(Patient).where(Patient.id == order.patient_id))).scalars().one()
        await notify(db, event="lab_result_ready", patient=patient, context={}, whatsapp_sender=whatsapp_sender, sms_sender=sms_sender)
    await db.commit(); return await _order(db, order.id, current_user.clinic_id)

@router.post("/orders/{order_id}/results", response_model=LabOrderResponse)
async def enter_results(order_id: UUID, payload: LabResultsCreate, current_user: ClinicStaff = Depends(require_permission("can_manage_lab_tests")), db: AsyncSession = Depends(get_db)):
    order = await _order(db, order_id, current_user.clinic_id)
    if order.status in {"cancelled", "verified"}: raise HTTPException(400, "Cannot enter results for this order")
    by_id = {item.id: item for item in order.items}
    for entry in payload.results:
        item = by_id.get(entry.order_item_id)
        if not item: raise HTTPException(400, "Result item does not belong to this order")
        if entry.report_id and not (await db.execute(select(ReportRecord).where(ReportRecord.id == entry.report_id, ReportRecord.clinic_id == order.clinic_id, ReportRecord.patient_id == order.patient_id, ReportRecord.is_deleted.is_(False)))).scalars().first(): raise HTTPException(404, "Attached report not found")
        values = {"value": entry.value, "unit": entry.unit or item.unit, "flag": result_flag(entry.value, item.reference_range), "resulted_by": current_user.id, "resulted_at": datetime.utcnow(), "report_id": entry.report_id}
        if item.result:
            for key, value in values.items(): setattr(item.result, key, value)
        else: db.add(LabResult(order_item_id=item.id, **values))
    await db.flush(); order = await _order(db, order.id, current_user.clinic_id)
    if payload.auto_invoice: await _invoice(db, order)
    await db.commit(); return await _order(db, order.id, current_user.clinic_id)
