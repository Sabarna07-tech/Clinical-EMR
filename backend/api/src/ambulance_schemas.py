"""Pydantic schemas for the Ambulance Service domain."""
from __future__ import annotations

from datetime import datetime
from uuid import UUID

from pydantic import BaseModel, ConfigDict


# --- Ambulance (fleet) ---

class AmbulanceBase(BaseModel):
    registration_number: str
    vehicle_type: str = "BLS"
    branch_id: UUID | None = None
    driver_id: UUID | None = None
    driver_name: str | None = None
    driver_phone: str | None = None
    capacity: int = 1
    equipment: dict = {}
    base_fare: float = 0
    per_km_rate: float = 0


class AmbulanceCreate(AmbulanceBase):
    clinic_id: UUID | None = None


class AmbulanceUpdate(BaseModel):
    registration_number: str | None = None
    vehicle_type: str | None = None
    branch_id: UUID | None = None
    driver_id: UUID | None = None
    driver_name: str | None = None
    driver_phone: str | None = None
    capacity: int | None = None
    equipment: dict | None = None
    base_fare: float | None = None
    per_km_rate: float | None = None
    is_active: bool | None = None


class AmbulanceResponse(AmbulanceBase):
    id: UUID
    clinic_id: UUID
    status: str
    current_lat: float | None = None
    current_lng: float | None = None
    last_location_at: datetime | None = None
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


class AmbulanceStatusUpdate(BaseModel):
    status: str  # available | maintenance | offline


class AmbulanceDriverAssign(BaseModel):
    driver_id: UUID | None = None
    driver_name: str | None = None
    driver_phone: str | None = None


# --- Requests (dispatch/booking) ---

class AmbulanceRequestCreate(BaseModel):
    patient_id: UUID | None = None  # staff may book for a patient; patients default to self
    vehicle_type: str = "BLS"
    request_type: str = "emergency"  # emergency | scheduled | non_emergency
    priority: str = "normal"
    pickup_address: str
    pickup_lat: float | None = None
    pickup_lng: float | None = None
    destination_facility_id: UUID | None = None
    destination_address: str | None = None
    destination_lat: float | None = None
    destination_lng: float | None = None
    contact_phone: str
    chief_complaint: str | None = None
    notes: str | None = None
    scheduled_at: datetime | None = None


class AmbulanceRequestResponse(BaseModel):
    id: UUID
    clinic_id: UUID
    patient_id: UUID | None = None
    requested_by_type: str
    requested_by_id: UUID
    ambulance_id: UUID | None = None
    vehicle_type: str
    request_type: str
    priority: str
    status: str
    pickup_address: str
    pickup_lat: float | None = None
    pickup_lng: float | None = None
    destination_facility_id: UUID | None = None
    destination_address: str | None = None
    destination_lat: float | None = None
    destination_lng: float | None = None
    contact_phone: str
    chief_complaint: str | None = None
    notes: str | None = None
    scheduled_at: datetime | None = None
    distance_km: float | None = None
    estimated_fare: float | None = None
    final_fare: float | None = None
    invoice_id: UUID | None = None
    cancellation_reason: str | None = None
    requested_at: datetime
    assigned_at: datetime | None = None
    dispatched_at: datetime | None = None
    arrived_at: datetime | None = None
    loaded_at: datetime | None = None
    completed_at: datetime | None = None
    cancelled_at: datetime | None = None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


class AmbulanceRequestStatusUpdate(BaseModel):
    status: str
    note: str | None = None
    cancellation_reason: str | None = None


class AmbulanceAssignRequest(BaseModel):
    ambulance_id: UUID


class AmbulanceCancelRequest(BaseModel):
    reason: str


# --- Fare estimation ---

class FareEstimateRequest(BaseModel):
    vehicle_type: str = "BLS"
    distance_km: float | None = None
    pickup_lat: float | None = None
    pickup_lng: float | None = None
    destination_lat: float | None = None
    destination_lng: float | None = None


class FareEstimateResponse(BaseModel):
    vehicle_type: str
    base_fare: float
    per_km_rate: float
    distance_km: float
    estimated_fare: float


# --- Tracking ---

class AmbulanceLocationUpdate(BaseModel):
    lat: float
    lng: float


class TrackingResponse(BaseModel):
    request_id: UUID
    status: str
    lat: float | None = None
    lng: float | None = None
    last_location_at: datetime | None = None
    eta_minutes: float | None = None
    ambulance_registration: str | None = None
    driver_name: str | None = None
    driver_phone: str | None = None


class VehicleTypeInfo(BaseModel):
    type: str
    label: str
    base_fare: float
    per_km_rate: float
    available_count: int
