"""SQLAlchemy ORM models for pharmacy inventory + dispensing.

Separated from the clinic-level ``models.py`` to keep the codebase modular
(mirrors ``ambulance_models.py``/``queue_models.py``). Shares the same
``Base`` from ``database.py`` so Alembic sees it.

Layers, narrowest to widest:

* ``PharmacyItem`` — a clinic's catalog row for one stocked product (may
  optionally link a ``medicine_master`` row for search/autocomplete).
* ``StockBatch`` — one received batch/lot of a ``PharmacyItem``, with its own
  expiry and remaining quantity. FEFO (first-expiry-first-out) dispensing
  always consumes the batch with the earliest ``expiry_date`` first.
* ``DispenseRecord``/``DispenseLine`` — one dispensing event against a
  prescription order, and the batch(es)/quantities it actually drew from —
  the audit trail a GST/stock report is built on.
"""
from __future__ import annotations

import uuid
from datetime import date, datetime

from sqlalchemy import (
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    func,
)
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column

from .database import Base


class PharmacyItem(Base):
    """A clinic's catalog row for one stocked product."""

    __tablename__ = "pharmacy_items"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    # Optional: not every stocked product needs to exist in the 254k-row
    # medicine_master import (e.g. clinic-specific consumables).
    medicine_master_id: Mapped[int | None] = mapped_column(Integer, ForeignKey("medicine_master.id"), nullable=True)
    name: Mapped[str] = mapped_column(String(500), nullable=False)
    hsn_code: Mapped[str | None] = mapped_column(String(20), nullable=True)
    gst_rate: Mapped[float] = mapped_column(Numeric(5, 2), nullable=False, default=0)
    unit: Mapped[str | None] = mapped_column(String(50), nullable=True)  # strip, bottle, tablet, ...
    mrp: Mapped[float | None] = mapped_column(Numeric(10, 2), nullable=True)
    sale_price: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0)
    # Alert threshold for GET /v1/pharmacy/stock/low — total quantity across
    # this item's active batches at/below this triggers a low-stock alert.
    reorder_level: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), onupdate=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


class StockBatch(Base):
    """One received batch/lot of a ``PharmacyItem``.

    ``quantity`` is the batch's current remaining count; dispensing
    decrements it via an atomic conditional ``UPDATE`` guarded on
    ``quantity >= requested`` (see routers/pharmacy.py), never a plain
    check-then-set, so two concurrent dispenses can't oversell the same
    batch.
    """

    __tablename__ = "stock_batches"
    __table_args__ = (
        UniqueConstraint("pharmacy_item_id", "batch_no", name="uq_stock_batch_item_lot"),
    )

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    pharmacy_item_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("pharmacy_items.id"), nullable=False, index=True)
    batch_no: Mapped[str] = mapped_column(String(100), nullable=False)
    expiry_date: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    quantity: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    purchase_price: Mapped[float | None] = mapped_column(Numeric(10, 2), nullable=True)
    received_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


class DispenseRecord(Base):
    """One dispensing event against a signed prescription order."""

    __tablename__ = "dispense_records"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    prescription_order_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("prescription_orders.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=False, index=True)
    dispensed_by: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=False)
    # Set only when the dispense also generated a pharmacy invoice.
    invoice_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("invoices.id"), nullable=True)
    dispensed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)


class DispenseLine(Base):
    """Which batch (and how much of it) filled one item of a dispense."""

    __tablename__ = "dispense_lines"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    dispense_record_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("dispense_records.id"), nullable=False, index=True)
    pharmacy_item_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("pharmacy_items.id"), nullable=False)
    stock_batch_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("stock_batches.id"), nullable=False)
    quantity: Mapped[int] = mapped_column(Integer, nullable=False)
    # Snapshotted from PharmacyItem.sale_price at dispense time, so a later
    # price change never rewrites what a patient was actually charged.
    unit_price: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False)
