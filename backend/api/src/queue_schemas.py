"""Pydantic schemas for OPD queue / token management."""
from __future__ import annotations

from datetime import date, datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict


class QueueTokenCreate(BaseModel):
    doctor_id: UUID | None = None
    patient_id: UUID | None = None  # None + patient_name => walk-in
    patient_name: str | None = None
    appointment_id: UUID | None = None
    priority: str = "normal"  # normal | urgent
    service_date: date | None = None  # defaults to today
    notes: str | None = None


class QueueTokenResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    doctor_id: UUID | None = None
    patient_id: UUID | None = None
    patient_name: str | None = None
    appointment_id: UUID | None = None
    visit_id: UUID | None = None
    service_date: date
    token_number: int
    status: str
    priority: str
    notes: str | None = None
    issued_at: datetime
    called_at: datetime | None = None
    served_at: datetime | None = None
    completed_at: datetime | None = None

    model_config = ConfigDict(from_attributes=True)


class QueueTokenStatusUpdate(BaseModel):
    status: str  # in_service | completed | skipped | no_show | waiting (requeue)
    visit_id: UUID | None = None  # optionally link on completion


class MyTokenResponse(QueueTokenResponse):
    # 1-based rank among still-active tokens ahead of (and including) this one;
    # 0 once the token is no longer waiting/called (in service or terminal).
    position: int
    estimated_wait_minutes: float | None = None


class NowServingResponse(BaseModel):
    doctor_id: UUID | None = None
    service_date: date
    current: QueueTokenResponse | None = None
    next_up: list[QueueTokenResponse] = []
