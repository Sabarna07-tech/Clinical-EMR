"""Billing / Invoices router — full CRUD with payment tracking.

Statuses: draft → issued → partially_paid → paid | cancelled
"""
from __future__ import annotations

import logging
import os
from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.concurrency import run_in_threadpool
from sqlalchemy.ext.asyncio import AsyncSession

from ..audit import log_audit
from ..database import get_db
from ..gst import build_invoice_line, line_total
from ..messaging import MessageChannel, get_whatsapp_sender
from ..models import Clinic, ClinicStaff, InvoiceLineItem, InvoiceRecord, Patient, ProcessedStripeEvent
from ..notify import notify
from ..permissions import require_permission
from ..schemas import GstReportResponse, GstReportRow, InvoiceCreateSchema, InvoicePayRequest, InvoiceResponse
from ..security import as_uuid, get_current_user_token, verify_patient_access
from ..sms import SmsSender, get_sms_sender
from datetime import date
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import selectinload

router = APIRouter()


async def _ensure_invoice_exists(db: AsyncSession, invoice_id: UUID, clinic_id: UUID) -> InvoiceRecord:
    invoice = (
        (await db.execute(select(InvoiceRecord).options(selectinload(InvoiceRecord.line_items))
        .filter(InvoiceRecord.id == invoice_id, InvoiceRecord.clinic_id == clinic_id))).scalars().first()
    )
    if not invoice:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Invoice not found")
    return invoice


@router.post(
    "/",
    response_model=InvoiceResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_invoice(
    payload: InvoiceCreateSchema,
    current_user: ClinicStaff = Depends(require_permission("can_manage_billing")),
    db: AsyncSession = Depends(get_db),
    whatsapp_sender: MessageChannel = Depends(get_whatsapp_sender),
    sms_sender: SmsSender = Depends(get_sms_sender),
):
    """Create a new invoice with line items."""
    patient = (
        await db.execute(select(Patient).filter(Patient.id == payload.patient_id, Patient.clinic_id == payload.clinic_id))
    ).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
    clinic = (await db.execute(select(Clinic).filter(Clinic.id == payload.clinic_id))).scalars().first()

    invoice = InvoiceRecord(
        clinic_id=payload.clinic_id,
        patient_id=payload.patient_id,
        visit_id=payload.visit_id,
        total_amount=0.0,
        paid_amount=0.0,
        status="draft",
        notes=payload.notes,
    )
    db.add(invoice)
    await db.flush()

    total = 0.0
    for item_data in payload.line_items:
        line = build_invoice_line(
            invoice_id=invoice.id,
            description=item_data.description,
            quantity=item_data.quantity,
            unit_price=item_data.unit_price,
            hsn_code=item_data.hsn_code,
            gst_rate=item_data.gst_rate,
            clinic_state=clinic.state if clinic else None,
            patient_state=patient.state,
        )
        db.add(line)
        total += line_total(line)
    invoice.total_amount = total

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=payload.clinic_id,
        action="create_invoice",
        entity_type="invoice",
        entity_id=invoice.id,
        details={"total_amount": float(total), "line_item_count": len(payload.line_items)},
    )

    await notify(
        db,
        event="invoice_issued",
        patient=patient,
        context={"total_amount": f"{float(total):.2f}"},
        whatsapp_sender=whatsapp_sender,
        sms_sender=sms_sender,
    )

    await db.commit()
    # A bare db.refresh() doesn't eager-load relationships, and InvoiceResponse
    # serializes line_items — lazily loading it here would hit the DB outside
    # an async context and crash. Re-fetch with the same eager load
    # _ensure_invoice_exists uses.
    return await _ensure_invoice_exists(db, invoice.id, payload.clinic_id)


@router.get("/", response_model=list[InvoiceResponse])
async def list_invoices(
    clinic_id: UUID | None = Query(default=None),
    patient_id: Optional[UUID] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """List invoices with optional filters."""
    actual_clinic_id = token.get("clinic_id")
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
    verify_patient_access(token, patient_id or token.get("sub"), actual_clinic_id)
    actual_clinic_id = as_uuid(actual_clinic_id)
    patient_id = as_uuid(patient_id)
    query = select(InvoiceRecord).options(selectinload(InvoiceRecord.line_items)).filter(InvoiceRecord.clinic_id == actual_clinic_id)
    if patient_id:
        query = query.filter(InvoiceRecord.patient_id == patient_id)
    if status_filter:
        query = query.filter(InvoiceRecord.status == status_filter)
    query = query.order_by(InvoiceRecord.created_at.desc(), InvoiceRecord.id.asc())
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()


@router.get("/gst-report", response_model=GstReportResponse)
async def gst_report(
    from_date: date = Query(..., alias="from"),
    to_date: date = Query(..., alias="to"),
    current_user: ClinicStaff = Depends(require_permission("can_manage_billing")),
    db: AsyncSession = Depends(get_db),
):
    """GST filing summary: taxable value + tax, grouped by rate, over a date
    range. Registered ahead of GET /{invoice_id} so "gst-report" is never
    swallowed as a UUID path param. Cancelled invoices are excluded — nothing
    was ever actually supplied under them."""
    rows = (
        await db.execute(
            select(
                InvoiceLineItem.gst_rate,
                func.sum(InvoiceLineItem.taxable_value),
                func.sum(InvoiceLineItem.cgst_amount),
                func.sum(InvoiceLineItem.sgst_amount),
                func.sum(InvoiceLineItem.igst_amount),
            )
            .join(InvoiceRecord, InvoiceLineItem.invoice_id == InvoiceRecord.id)
            .filter(
                InvoiceRecord.clinic_id == current_user.clinic_id,
                InvoiceRecord.status != "cancelled",
                func.date(InvoiceRecord.created_at) >= from_date,
                func.date(InvoiceRecord.created_at) <= to_date,
            )
            .group_by(InvoiceLineItem.gst_rate)
            .order_by(InvoiceLineItem.gst_rate)
        )
    ).all()

    report_rows = [
        GstReportRow(
            gst_rate=float(rate),
            taxable_value=float(taxable or 0),
            cgst_amount=float(cgst or 0),
            sgst_amount=float(sgst or 0),
            igst_amount=float(igst or 0),
        )
        for rate, taxable, cgst, sgst, igst in rows
    ]

    return GstReportResponse(
        from_date=from_date,
        to_date=to_date,
        rows=report_rows,
        grand_taxable_value=sum(r.taxable_value for r in report_rows),
        grand_tax=sum(r.cgst_amount + r.sgst_amount + r.igst_amount for r in report_rows),
    )


@router.get("/{invoice_id}", response_model=InvoiceResponse)
async def get_invoice(
    invoice_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """Get a single invoice with its line items."""
    actual_clinic_id = as_uuid(token.get("clinic_id"))
    invoice = await _ensure_invoice_exists(db, invoice_id, actual_clinic_id)
    verify_patient_access(token, invoice.patient_id, actual_clinic_id)
    return invoice


@router.patch("/{invoice_id}/pay", response_model=InvoiceResponse)
async def pay_invoice(
    invoice_id: UUID,
    payment: InvoicePayRequest,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_billing")),
    db: AsyncSession = Depends(get_db),
    whatsapp_sender: MessageChannel = Depends(get_whatsapp_sender),
    sms_sender: SmsSender = Depends(get_sms_sender),
):
    """Record a payment (partial or full) on an invoice."""
    actual_clinic_id = current_user.clinic_id
    invoice = await _ensure_invoice_exists(db, invoice_id, actual_clinic_id)
    if invoice.status == "cancelled":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot pay a cancelled invoice.",
        )
    if invoice.status == "paid":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invoice is already fully paid.",
        )

    new_paid = float(invoice.paid_amount) + payment.amount
    invoice.paid_amount = min(new_paid, float(invoice.total_amount))

    if float(invoice.paid_amount) >= float(invoice.total_amount):
        invoice.status = "paid"
    else:
        invoice.status = "partially_paid"

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="pay_invoice",
        entity_type="invoice",
        entity_id=invoice.id,
        details={
            "payment_amount": payment.amount,
            "payment_method": payment.payment_method,
            "new_paid_total": float(invoice.paid_amount),
            "new_status": invoice.status,
        },
    )

    patient = (
        await db.execute(select(Patient).filter(Patient.id == invoice.patient_id))
    ).scalars().first()
    if patient is not None:
        await notify(
            db,
            event="payment_received",
            patient=patient,
            context={"payment_amount": f"{payment.amount:.2f}"},
            whatsapp_sender=whatsapp_sender,
            sms_sender=sms_sender,
        )

    await db.commit()
    # A bare db.refresh() expires (and doesn't eager-reload) the line_items
    # relationship that InvoiceResponse serializes; lazily loading it here
    # would hit the DB outside an async context and crash. Re-fetch with the
    # same eager load _ensure_invoice_exists uses.
    return await _ensure_invoice_exists(db, invoice.id, actual_clinic_id)


@router.patch("/{invoice_id}/cancel", response_model=InvoiceResponse)
async def cancel_invoice(
    invoice_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_billing")),
    db: AsyncSession = Depends(get_db),
):
    """Cancel an invoice."""
    actual_clinic_id = current_user.clinic_id
    invoice = await _ensure_invoice_exists(db, invoice_id, actual_clinic_id)
    if invoice.status == "paid":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot cancel a fully paid invoice. Issue a refund instead.",
        )

    invoice.status = "cancelled"

    await log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="cancel_invoice",
        entity_type="invoice",
        entity_id=invoice.id,
    )
    await db.commit()
    # A bare db.refresh() expires (and doesn't eager-reload) the line_items
    # relationship that InvoiceResponse serializes; lazily loading it here
    # would hit the DB outside an async context and crash. Re-fetch with the
    # same eager load _ensure_invoice_exists uses.
    return await _ensure_invoice_exists(db, invoice.id, actual_clinic_id)


logger = logging.getLogger(__name__)


def _stripe_client():
    """Returns the configured stripe module or raises 503 when not set up."""
    secret_key = os.getenv("STRIPE_SECRET_KEY")
    if not secret_key:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Stripe is not configured (STRIPE_SECRET_KEY missing)",
        )
    try:
        import stripe
    except ImportError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Stripe SDK is not installed",
        ) from exc
    stripe.api_key = secret_key
    return stripe


@router.post("/{invoice_id}/pay-intent")
async def create_pay_intent(
    invoice_id: UUID,
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """Create a Stripe PaymentIntent for the outstanding invoice balance.

    Patients can pay their own invoices from the companion app; staff can
    also generate an intent for in-clinic card payments.
    """
    actual_clinic_id = token.get("clinic_id")
    invoice = await _ensure_invoice_exists(db, invoice_id, actual_clinic_id)
    verify_patient_access(token, invoice.patient_id, actual_clinic_id)

    if invoice.status in ("paid", "cancelled"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invoice is {invoice.status}; nothing to pay.",
        )

    outstanding = float(invoice.total_amount) - float(invoice.paid_amount)
    if outstanding <= 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invoice has no outstanding balance.",
        )

    stripe = _stripe_client()
    currency = os.getenv("STRIPE_CURRENCY", "inr")

    intent = await run_in_threadpool(
        lambda: stripe.PaymentIntent.create(
            amount=int(round(outstanding * 100)),
            currency=currency,
            automatic_payment_methods={"enabled": True},
            metadata={
                "invoice_id": str(invoice.id),
                "clinic_id": str(invoice.clinic_id),
                "patient_id": str(invoice.patient_id),
            },
        )
    )

    if invoice.status == "draft":
        invoice.status = "issued"
        await db.commit()

    return {
        "client_secret": intent.client_secret,
        "publishable_key": os.getenv("STRIPE_PUBLISHABLE_KEY"),
        "amount": outstanding,
        "currency": currency,
    }


@router.post("/webhook/stripe", include_in_schema=True)
async def stripe_webhook(
    request: Request,
    db: AsyncSession = Depends(get_db),
):
    """Stripe webhook receiver: reconciles successful payments onto invoices."""
    webhook_secret = os.getenv("STRIPE_WEBHOOK_SECRET")
    if not webhook_secret:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Stripe webhook is not configured",
        )

    stripe = _stripe_client()
    payload = await request.body()
    signature = request.headers.get("stripe-signature", "")

    try:
        event = stripe.Webhook.construct_event(payload, signature, webhook_secret)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid webhook signature",
        ) from exc

    # Idempotency: Stripe may redeliver the same event (retries, at-least-once
    # delivery). Record the event id before applying anything; if it's already
    # recorded, this is a duplicate and we short-circuit without re-reconciling.
    event_id = event["id"]
    already_processed = (
        await db.execute(
            select(ProcessedStripeEvent).filter(ProcessedStripeEvent.event_id == event_id)
        )
    ).scalars().first()
    if already_processed:
        return {"received": True}

    db.add(ProcessedStripeEvent(event_id=event_id, type=event["type"]))
    try:
        await db.flush()
    except IntegrityError:
        # A concurrent duplicate delivery inserted the same id first; treat this
        # delivery as a no-op so the payment is applied exactly once.
        await db.rollback()
        return {"received": True}

    if event["type"] == "payment_intent.succeeded":
        intent = event["data"]["object"]
        invoice_id = (intent.get("metadata") or {}).get("invoice_id")
        amount_received = (intent.get("amount_received") or 0) / 100.0

        if invoice_id:
            invoice = (
                (await db.execute(
                    select(InvoiceRecord).filter(InvoiceRecord.id == UUID(invoice_id))
                )).scalars().first()
            )
            if invoice and invoice.status not in ("paid", "cancelled"):
                new_paid = float(invoice.paid_amount) + amount_received
                invoice.paid_amount = min(new_paid, float(invoice.total_amount))
                invoice.status = (
                    "paid"
                    if float(invoice.paid_amount) >= float(invoice.total_amount)
                    else "partially_paid"
                )
                logger.info(
                    "Stripe payment reconciled: invoice=%s amount=%.2f status=%s",
                    invoice_id,
                    amount_received,
                    invoice.status,
                )

    # One commit persists both the processed-event record and any reconciliation
    # atomically, so the dedup marker and the payment can't diverge.
    await db.commit()
    return {"received": True}
