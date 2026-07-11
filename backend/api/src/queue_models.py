"""SQLAlchemy ORM models for OPD queue / token management.

Separated from the clinic-level ``models.py`` to keep the codebase modular
(mirrors ``ambulance_models.py``). Shares the same ``Base`` from
``database.py`` so Alembic sees it.

Token numbering is per ``(clinic_id, doctor_id, service_date)``, computed as
``MAX(token_number) + 1`` under the same transaction as the insert, with the
unique constraint below as a race backstop for the common case (a specific
doctor's queue). Note: standard SQL treats every ``NULL`` as distinct for
uniqueness purposes, so the backstop does not fully cover the "general
queue" case (``doctor_id IS NULL``) under concurrent inserts — acceptable
for a single front-desk workstation issuing tokens one at a time, which is
the actual use case; a true multi-writer general queue would need a
sentinel non-null "no doctor" id instead of NULL to close that gap.
"""
from __future__ import annotations

import uuid
from datetime import date, datetime

from sqlalchemy import Date, DateTime, ForeignKey, Integer, String, UniqueConstraint, func
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column

from .database import Base

QUEUE_TOKEN_STATUSES = ("waiting", "called", "in_service", "completed", "skipped", "no_show")
QUEUE_PRIORITIES = ("normal", "urgent")

# Statuses that still occupy a place in the live queue (used for position math).
QUEUE_ACTIVE_STATUSES = ("waiting", "called")


class QueueToken(Base):
    """A single OPD queue token: one patient's place in a doctor's (or the
    clinic's general) queue for one service day."""

    __tablename__ = "queue_tokens"
    __table_args__ = (
        UniqueConstraint(
            "clinic_id", "doctor_id", "service_date", "token_number",
            name="uq_queue_token_slot",
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    clinic_id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinics.id"), nullable=False, index=True)
    # Nullable: a token can sit in a general (not-doctor-specific) queue.
    doctor_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("clinic_staff.id"), nullable=True, index=True)
    # Nullable: a walk-in with no patient record yet uses `patient_name` instead.
    patient_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("patients.id"), nullable=True, index=True)
    patient_name: Mapped[str | None] = mapped_column(String(200), nullable=True)
    appointment_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("appointments.id"), nullable=True)
    # Linked (not auto-created) once the doctor's own Add Visit flow creates
    # the real visit record — see routers/queue.py's status-update handler.
    visit_id: Mapped[uuid.UUID | None] = mapped_column(PGUUID(as_uuid=True), ForeignKey("visits.id"), nullable=True)

    service_date: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    token_number: Mapped[int] = mapped_column(Integer, nullable=False)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="waiting", index=True)
    priority: Mapped[str] = mapped_column(String(20), nullable=False, default="normal")
    notes: Mapped[str | None] = mapped_column(String(500), nullable=True)

    issued_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
    called_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    served_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
