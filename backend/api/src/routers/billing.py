"""Billing/invoices router placeholder with strict clinic scoping."""
from __future__ import annotations

from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Query, status
from pydantic import BaseModel

router = APIRouter()


class InvoiceItem(BaseModel):
    description: str
    quantity: int = 1
    unit_price: float


class Invoice(BaseModel):
    clinic_id: UUID
    patient_id: UUID
    visit_id: Optional[UUID] = None
    total_amount: float = 0.0
    paid_amount: float = 0.0
    status: str = "draft"
    line_items: list[InvoiceItem] = []


@router.get("/")
async def list_invoices(clinic_id: UUID = Query(...), patient_id: Optional[UUID] = Query(default=None)):
    return {"clinic_id": str(clinic_id), "patient_id": str(patient_id) if patient_id else None, "items": []}


@router.post("/", status_code=status.HTTP_201_CREATED)
async def create_invoice(invoice: Invoice):
    return {**invoice.model_dump(mode="json"), "id": "00000000-0000-0000-0000-000000000001"}
