"""Billing / invoices router stub."""
from fastapi import APIRouter
from pydantic import BaseModel
from typing import Optional, List

router = APIRouter()


class InvoiceItem(BaseModel):
    description: str
    quantity: int = 1
    unit_price: float


class Invoice(BaseModel):
    id: Optional[int] = None
    patient_id: int
    visit_id: Optional[int] = None
    total_amount: float = 0.0
    paid_amount: float = 0.0
    status: str = "draft"
    line_items: List[InvoiceItem] = []


@router.get("/")
async def list_invoices():
    return []


@router.post("/", status_code=201)
async def create_invoice(invoice: Invoice):
    return {**invoice.model_dump(), "id": 1}
