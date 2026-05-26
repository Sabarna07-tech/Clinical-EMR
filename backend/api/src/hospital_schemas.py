"""Pydantic schemas for hospital / admin models."""
from __future__ import annotations

from datetime import date, datetime
from typing import Any, Generic, TypeVar
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field

T = TypeVar("T")

class PaginatedResponse(BaseModel, Generic[T]):
    items: list[T]
    total: int
    page: int
    size: int



# ═══════════════════════════════════════════════════════════════════════════════
# 1. ORGANIZATION
# ═══════════════════════════════════════════════════════════════════════════════


# --- HospitalOrganization ---

class HospitalOrganizationCreate(BaseModel):
    name: str
    legal_name: str | None = None
    registration_number: str | None = None
    address: str | None = None
    contact_email: str | None = None
    contact_phone: str | None = None
    logo_url: str | None = None


class HospitalOrganizationResponse(BaseModel):
    id: UUID
    name: str
    legal_name: str | None = None
    registration_number: str | None = None
    address: str | None = None
    contact_email: str | None = None
    contact_phone: str | None = None
    logo_url: str | None = None
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- Branch ---

class BranchCreate(BaseModel):
    org_id: UUID
    clinic_id: UUID | None = None
    name: str
    address: str | None = None
    city: str | None = None
    state: str | None = None
    pincode: str | None = None
    phone: str | None = None


class BranchResponse(BaseModel):
    id: UUID
    org_id: UUID
    clinic_id: UUID | None = None
    name: str
    address: str | None = None
    city: str | None = None
    state: str | None = None
    pincode: str | None = None
    phone: str | None = None
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- Department ---

class DepartmentCreate(BaseModel):
    org_id: UUID
    branch_id: UUID
    name: str
    code: str
    head_staff_id: UUID | None = None


class DepartmentResponse(BaseModel):
    id: UUID
    org_id: UUID
    branch_id: UUID
    name: str
    code: str
    head_staff_id: UUID | None = None
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- Room ---

class RoomCreate(BaseModel):
    branch_id: UUID
    department_id: UUID | None = None
    name: str
    room_type: str = "consultation"
    floor: str | None = None
    capacity: int = 1


class RoomResponse(BaseModel):
    id: UUID
    branch_id: UUID
    department_id: UUID | None = None
    name: str
    room_type: str
    floor: str | None = None
    capacity: int
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- Counter ---

class CounterCreate(BaseModel):
    branch_id: UUID
    name: str
    counter_type: str = "registration"


class CounterResponse(BaseModel):
    id: UUID
    branch_id: UUID
    name: str
    counter_type: str
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# ═══════════════════════════════════════════════════════════════════════════════
# 2. STAFF LIFECYCLE
# ═══════════════════════════════════════════════════════════════════════════════


# --- StaffInvite ---

class StaffInviteCreate(BaseModel):
    org_id: UUID
    branch_id: UUID | None = None
    email: str | None = None
    phone: str | None = None
    role: str


class StaffInviteResponse(BaseModel):
    id: UUID
    org_id: UUID
    branch_id: UUID | None = None
    invited_by: UUID
    email: str | None = None
    phone: str | None = None
    role: str
    status: str
    expires_at: datetime
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- RoleTemplate ---

class RoleTemplateCreate(BaseModel):
    org_id: UUID
    name: str
    description: str | None = None
    permissions: dict[str, Any] = Field(default_factory=dict)
    is_system: bool = False


class RoleTemplateResponse(BaseModel):
    id: UUID
    org_id: UUID
    name: str
    description: str | None = None
    permissions: dict[str, Any] = Field(default_factory=dict)
    is_system: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- StaffShift ---

class StaffShiftCreate(BaseModel):
    org_id: UUID
    branch_id: UUID
    staff_id: UUID
    shift_date: date
    start_time: str
    end_time: str
    shift_type: str = "morning"


class StaffShiftResponse(BaseModel):
    id: UUID
    org_id: UUID
    branch_id: UUID
    staff_id: UUID
    shift_date: date
    start_time: str
    end_time: str
    shift_type: str
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- AttendanceLog ---

class AttendanceLogCreate(BaseModel):
    org_id: UUID
    branch_id: UUID
    staff_id: UUID
    check_in: datetime
    check_out: datetime | None = None
    status: str = "present"
    source: str = "manual"
    notes: str | None = None


class AttendanceLogResponse(BaseModel):
    id: UUID
    org_id: UUID
    branch_id: UUID
    staff_id: UUID
    check_in: datetime
    check_out: datetime | None = None
    status: str
    source: str
    notes: str | None = None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# ═══════════════════════════════════════════════════════════════════════════════
# 3. MASTER DATA
# ═══════════════════════════════════════════════════════════════════════════════


# --- ServiceCatalog ---

class ServiceCatalogCreate(BaseModel):
    org_id: UUID
    name: str
    code: str
    category: str = "consultation"
    default_price: float = 0.0
    duration_minutes: int | None = None


class ServiceCatalogResponse(BaseModel):
    id: UUID
    org_id: UUID
    name: str
    code: str
    category: str
    default_price: float
    duration_minutes: int | None = None
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- TariffPlan ---

class TariffPlanCreate(BaseModel):
    org_id: UUID
    branch_id: UUID | None = None
    name: str
    service_id: UUID
    price: float
    effective_from: date
    effective_to: date | None = None
    patient_category: str = "general"


class TariffPlanResponse(BaseModel):
    id: UUID
    org_id: UUID
    branch_id: UUID | None = None
    name: str
    service_id: UUID
    price: float
    effective_from: date
    effective_to: date | None = None
    patient_category: str
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- TaxRule ---

class TaxRuleCreate(BaseModel):
    org_id: UUID
    name: str
    tax_type: str = "gst"
    rate_percent: float
    applies_to: list[str] = Field(default_factory=list)
    effective_from: date
    effective_to: date | None = None


class TaxRuleResponse(BaseModel):
    id: UUID
    org_id: UUID
    name: str
    tax_type: str
    rate_percent: float
    applies_to: Any  # JSON
    effective_from: date
    effective_to: date | None = None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- DepartmentServiceMapping ---

class DepartmentServiceMappingCreate(BaseModel):
    department_id: UUID
    service_id: UUID
    is_primary: bool = False


class DepartmentServiceMappingResponse(BaseModel):
    id: UUID
    department_id: UUID
    service_id: UUID
    is_primary: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# ═══════════════════════════════════════════════════════════════════════════════
# 4. COMPLIANCE
# ═══════════════════════════════════════════════════════════════════════════════


# --- AccessLog ---

class AccessLogCreate(BaseModel):
    org_id: UUID
    staff_id: UUID | None = None
    patient_id: UUID | None = None
    resource_type: str
    resource_id: str | None = None
    action: str
    ip_address: str | None = None
    user_agent: str | None = None


class AccessLogResponse(BaseModel):
    id: UUID
    org_id: UUID
    staff_id: UUID | None = None
    patient_id: UUID | None = None
    resource_type: str
    resource_id: str | None = None
    action: str
    ip_address: str | None = None
    user_agent: str | None = None
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- DataExportRequest ---

class DataExportRequestCreate(BaseModel):
    org_id: UUID
    export_type: str
    filters: dict[str, Any] = Field(default_factory=dict)


class DataExportRequestResponse(BaseModel):
    id: UUID
    org_id: UUID
    requested_by: UUID
    export_type: str
    status: str
    filters: dict[str, Any] = Field(default_factory=dict)
    file_path: str | None = None
    completed_at: datetime | None = None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- RetentionPolicy ---

class RetentionPolicyCreate(BaseModel):
    org_id: UUID
    entity_type: str
    retention_days: int
    action: str = "archive"


class RetentionPolicyResponse(BaseModel):
    id: UUID
    org_id: UUID
    entity_type: str
    retention_days: int
    action: str
    is_active: bool
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


# --- DeletionRequest ---

class DeletionRequestCreate(BaseModel):
    org_id: UUID
    entity_type: str
    entity_id: str
    reason: str


class DeletionRequestResponse(BaseModel):
    id: UUID
    org_id: UUID
    requested_by: UUID
    entity_type: str
    entity_id: str
    reason: str
    status: str
    reviewed_by: UUID | None = None
    reviewed_at: datetime | None = None
    completed_at: datetime | None = None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)
