"""Pydantic schemas for pharmacy inventory / dispensing."""
from __future__ import annotations

from datetime import date, datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field


class PharmacyItemCreate(BaseModel):
    medicine_master_id: int | None = None
    name: str
    hsn_code: str | None = None
    gst_rate: float = 0
    unit: str | None = None
    mrp: float | None = None
    sale_price: float = 0
    reorder_level: int = 0


class PharmacyItemUpdate(BaseModel):
    name: str | None = None
    hsn_code: str | None = None
    gst_rate: float | None = None
    unit: str | None = None
    mrp: float | None = None
    sale_price: float | None = None
    reorder_level: int | None = None
    is_active: bool | None = None


class PharmacyItemResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    medicine_master_id: int | None = None
    name: str
    hsn_code: str | None = None
    gst_rate: float
    unit: str | None = None
    mrp: float | None = None
    sale_price: float
    reorder_level: int
    is_active: bool
    created_at: datetime
    updated_at: datetime
    # Sum of quantity across this item's batches — populated by the router
    # (not an ORM attribute), 0 when the caller didn't ask for it.
    total_stock: int = 0

    model_config = ConfigDict(from_attributes=True)


class StockReceiveRequest(BaseModel):
    pharmacy_item_id: UUID
    batch_no: str
    expiry_date: date
    quantity: int = Field(..., gt=0)
    purchase_price: float | None = None


class StockBatchResponse(BaseModel):
    id: UUID
    pharmacy_item_id: UUID
    batch_no: str
    expiry_date: date
    quantity: int
    purchase_price: float | None = None
    received_at: datetime

    model_config = ConfigDict(from_attributes=True)


class DispenseLineRequest(BaseModel):
    pharmacy_item_id: UUID
    quantity: int = Field(..., gt=0)


class DispenseRequest(BaseModel):
    prescription_order_id: UUID
    lines: list[DispenseLineRequest]
    create_invoice: bool = False
    notes: str | None = None


class DispenseLineResponse(BaseModel):
    pharmacy_item_id: UUID
    stock_batch_id: UUID
    batch_no: str
    quantity: int
    unit_price: float


class DispenseResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    prescription_order_id: UUID
    patient_id: UUID
    dispensed_by: UUID
    invoice_id: UUID | None = None
    dispensed_at: datetime
    notes: str | None = None
    lines: list[DispenseLineResponse]


class LowStockItem(BaseModel):
    pharmacy_item_id: UUID
    name: str
    total_stock: int
    reorder_level: int


class ExpiringBatch(BaseModel):
    stock_batch_id: UUID
    pharmacy_item_id: UUID
    item_name: str
    batch_no: str
    expiry_date: date
    quantity: int
