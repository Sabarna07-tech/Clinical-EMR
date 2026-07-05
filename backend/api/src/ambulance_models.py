"""SQLAlchemy ORM models for the Ambulance Service domain.

Separated from the clinic-level ``models.py`` to keep the codebase modular.
All models share the same ``Base`` from ``database.py`` so Alembic sees them.

Domain groups
─────────────
1. Fleet: Ambulance (vehicle registry with live location + fare rates)
2. Dispatch: AmbulanceRequest (booking + CAD-style lifecycle with per-status
   timestamps), AmbulanceStatusEvent (immutable transition log)
3. Tracking: AmbulanceLocationPing (append-only GPS time series per trip)
"""
from __future__ import annotations

import uuid
from datetime import datetime

from sqlalchemy import (
    Boolean,
    DateTime,
    ForeignKey,
    Integer,
    JSON,
    Numeric,
    String,
    Text,
    UniqueConstraint,
    func,
)
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .database import Base

# Vehicle categories modeled after Indian EMS operations (108/102 + private
# aggregators): BLS | ALS | ICU | PTV | NEONATAL | MORTUARY
AMBULANCE_VEHICLE_TYPES = ("BLS", "ALS", "ICU", "PTV", "NEONATAL", "MORTUARY")

# Fleet unit operational statuses
AMBULANCE_STATUSES = ("available", "on_trip", "maintenance", "offline")

# Dispatch lifecycle (CAD-style state machine). Terminal: completed | cancelled
AMBULANCE_REQUEST_STATUSES = (
    "requested",
    "assigned",
    "dispatched",
    "en_route_to_pickup",
    "arrived_at_pickup",
    "patient_loaded",
    "en_route_to_destination",
    "completed",
    "cancelled",
)


class Ambulance(Base):
    """A fleet vehicle registered to a clinic."""

    __tablename__ = "ambulances"
    __table_args__ = (
        UniqueConstraint("clinic_id", "registration_number", name="uq_ambulance_clinic_registration"),
    )

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    branch_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("branches.id"), nullable=True, index=True)
    registration_number: Mapped[str] = mapped_column(String(30), nullable=False)
    vehicle_type: Mapped[str] = mapped_column(String(20), nullable=False, default="BLS")  # BLS | ALS | ICU | PTV | NEONATAL | MORTUARY
    status: Mapped[str] = mapped_column(String(30), nullable=False, default="available")  # available | on_trip | maintenance | offline
    driver_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=True)
    driver_name: Mapped[str | None] = mapped_column(String(200), nullable=True)
    driver_phone: Mapped[str | None] = mapped_column(String(20), nullable=True)
    current_lat: Mapped[float | None] = mapped_column(Numeric(10, 7), nullable=True)
    current_lng: Mapped[float | None] = mapped_column(Numeric(10, 7), nullable=True)
    last_location_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    capacity: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    equipment: Mapped[dict] = mapped_column(JSON, nullable=False, default=dict)
    base_fare: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0)
    per_km_rate: Mapped[float] = mapped_column(Numeric(10, 2), nullable=False, default=0)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), onupdate=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)

    requests = relationship("AmbulanceRequest", back_populates="ambulance")


class AmbulanceRequest(Base):
    """A patient/staff booking and its dispatch lifecycle record."""

    __tablename__ = "ambulance_requests"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    patient_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=True, index=True)
    requested_by_type: Mapped[str] = mapped_column(String(20), nullable=False, default="patient")  # patient | staff
    requested_by_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), nullable=False)
    ambulance_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("ambulances.id"), nullable=True, index=True)
    vehicle_type: Mapped[str] = mapped_column(String(20), nullable=False, default="BLS")
    request_type: Mapped[str] = mapped_column(String(30), nullable=False, default="emergency")  # emergency | scheduled | non_emergency
    priority: Mapped[str] = mapped_column(String(20), nullable=False, default="normal")  # critical | high | normal
    status: Mapped[str] = mapped_column(String(40), nullable=False, default="requested", index=True)

    pickup_address: Mapped[str] = mapped_column(String(500), nullable=False)
    pickup_lat: Mapped[float | None] = mapped_column(Numeric(10, 7), nullable=True)
    pickup_lng: Mapped[float | None] = mapped_column(Numeric(10, 7), nullable=True)
    destination_facility_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("branches.id"), nullable=True)
    destination_address: Mapped[str | None] = mapped_column(String(500), nullable=True)
    destination_lat: Mapped[float | None] = mapped_column(Numeric(10, 7), nullable=True)
    destination_lng: Mapped[float | None] = mapped_column(Numeric(10, 7), nullable=True)
    contact_phone: Mapped[str] = mapped_column(String(20), nullable=False)
    chief_complaint: Mapped[str | None] = mapped_column(Text, nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    scheduled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    distance_km: Mapped[float | None] = mapped_column(Numeric(10, 2), nullable=True)
    estimated_fare: Mapped[float | None] = mapped_column(Numeric(10, 2), nullable=True)
    final_fare: Mapped[float | None] = mapped_column(Numeric(10, 2), nullable=True)
    invoice_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("invoices.id"), nullable=True)
    cancellation_reason: Mapped[str | None] = mapped_column(String(500), nullable=True)

    # Per-status timestamps (CAD response-time analytics)
    requested_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    assigned_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    dispatched_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    arrived_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    loaded_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    cancelled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), onupdate=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)

    ambulance = relationship("Ambulance", back_populates="requests")
    location_pings = relationship("AmbulanceLocationPing", back_populates="request", cascade="all, delete-orphan")
    status_events = relationship("AmbulanceStatusEvent", back_populates="request", cascade="all, delete-orphan")


class AmbulanceLocationPing(Base):
    """Append-only GPS time series recorded during an active trip."""

    __tablename__ = "ambulance_location_pings"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    request_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("ambulance_requests.id"), nullable=False, index=True)
    ambulance_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("ambulances.id"), nullable=False, index=True)
    lat: Mapped[float] = mapped_column(Numeric(10, 7), nullable=False)
    lng: Mapped[float] = mapped_column(Numeric(10, 7), nullable=False)
    recorded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)

    request = relationship("AmbulanceRequest", back_populates="location_pings")


class AmbulanceStatusEvent(Base):
    """Immutable log of lifecycle transitions on a request."""

    __tablename__ = "ambulance_status_events"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    request_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("ambulance_requests.id"), nullable=False, index=True)
    from_status: Mapped[str] = mapped_column(String(40), nullable=False)
    to_status: Mapped[str] = mapped_column(String(40), nullable=False)
    changed_by: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)

    request = relationship("AmbulanceRequest", back_populates="status_events")
