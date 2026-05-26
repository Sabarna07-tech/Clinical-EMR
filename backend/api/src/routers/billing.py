"""Billing / Invoices router — full CRUD with payment tracking.

Statuses: draft → issued → partially_paid → paid | cancelled
"""
from __future__ import annotations

from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from ..audit import log_audit
from ..database import get_db
from ..models import ClinicStaff, InvoiceLineItem, InvoiceRecord, Patient
from ..permissions import require_permission
from ..schemas import InvoiceCreateSchema, InvoicePayRequest, InvoiceResponse
from ..security import get_current_user_token, verify_patient_access

router = APIRouter()


def _ensure_invoice_exists(db: Session, invoice_id: UUID, clinic_id: UUID) -> InvoiceRecord:
    invoice = (
        db.query(InvoiceRecord)
        .filter(InvoiceRecord.id == invoice_id, InvoiceRecord.clinic_id == clinic_id)
        .first()
    )
    if not invoice:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Invoice not found")
    return invoice


@router.post(
    "/",
    response_model=InvoiceResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_invoice(
    payload: InvoiceCreateSchema,
    current_user: ClinicStaff = Depends(require_permission("can_manage_billing")),
    db: Session = Depends(get_db),
):
    """Create a new invoice with line items."""
    if not db.query(Patient).filter(Patient.id == payload.patient_id, Patient.clinic_id == payload.clinic_id).first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    total = sum(item.unit_price * item.quantity for item in payload.line_items)

    invoice = InvoiceRecord(
        clinic_id=payload.clinic_id,
        patient_id=payload.patient_id,
        visit_id=payload.visit_id,
        total_amount=total,
        paid_amount=0.0,
        status="draft",
        notes=payload.notes,
    )
    db.add(invoice)
    db.flush()

    for item_data in payload.line_items:
        line = InvoiceLineItem(
            invoice_id=invoice.id,
            description=item_data.description,
            quantity=item_data.quantity,
            unit_price=item_data.unit_price,
        )
        db.add(line)

    log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=payload.clinic_id,
        action="create_invoice",
        entity_type="invoice",
        entity_id=invoice.id,
        details={"total_amount": float(total), "line_item_count": len(payload.line_items)},
    )
    db.commit()
    db.refresh(invoice)
    return invoice


@router.get("/", response_model=list[InvoiceResponse])
def list_invoices(
    clinic_id: UUID | None = Query(default=None),
    patient_id: Optional[UUID] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """List invoices with optional filters."""
    actual_clinic_id = token.get("clinic_id")
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
    verify_patient_access(token, patient_id or token.get("sub"), actual_clinic_id)
    query = db.query(InvoiceRecord).filter(InvoiceRecord.clinic_id == actual_clinic_id)
    if patient_id:
        query = query.filter(InvoiceRecord.patient_id == patient_id)
    if status_filter:
        query = query.filter(InvoiceRecord.status == status_filter)
    return query.order_by(InvoiceRecord.created_at.desc()).offset(skip).limit(limit).all()


@router.get("/{invoice_id}", response_model=InvoiceResponse)
def get_invoice(
    invoice_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """Get a single invoice with its line items."""
    actual_clinic_id = token.get("clinic_id")
    invoice = _ensure_invoice_exists(db, invoice_id, actual_clinic_id)
    verify_patient_access(token, invoice.patient_id, actual_clinic_id)
    return invoice


@router.patch("/{invoice_id}/pay", response_model=InvoiceResponse)
def pay_invoice(
    invoice_id: UUID,
    payment: InvoicePayRequest,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_billing")),
    db: Session = Depends(get_db),
):
    """Record a payment (partial or full) on an invoice."""
    actual_clinic_id = current_user.clinic_id
    invoice = _ensure_invoice_exists(db, invoice_id, actual_clinic_id)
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

    log_audit(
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
    db.commit()
    db.refresh(invoice)
    return invoice


@router.patch("/{invoice_id}/cancel", response_model=InvoiceResponse)
def cancel_invoice(
    invoice_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_manage_billing")),
    db: Session = Depends(get_db),
):
    """Cancel an invoice."""
    actual_clinic_id = current_user.clinic_id
    invoice = _ensure_invoice_exists(db, invoice_id, actual_clinic_id)
    if invoice.status == "paid":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Cannot cancel a fully paid invoice. Issue a refund instead.",
        )

    invoice.status = "cancelled"

    log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="cancel_invoice",
        entity_type="invoice",
        entity_id=invoice.id,
    )
    db.commit()
    db.refresh(invoice)
    return invoice
