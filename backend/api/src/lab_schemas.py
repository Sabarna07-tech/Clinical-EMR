from __future__ import annotations
from datetime import datetime
from uuid import UUID
from pydantic import BaseModel, ConfigDict, Field

class LabTestCreate(BaseModel):
    name: str = Field(min_length=1, max_length=300); loinc_code: str | None = None; specimen: str | None = None
    price: float = Field(default=0, ge=0); reference_range: str | None = None; unit: str | None = None; service_catalog_id: UUID | None = None; is_active: bool = True
class LabTestUpdate(BaseModel):
    name: str | None = None; loinc_code: str | None = None; specimen: str | None = None; price: float | None = Field(default=None, ge=0)
    reference_range: str | None = None; unit: str | None = None; service_catalog_id: UUID | None = None; is_active: bool | None = None
class LabTestResponse(LabTestCreate):
    id: UUID; clinic_id: UUID
    model_config = ConfigDict(from_attributes=True)
class LabOrderCreate(BaseModel):
    patient_id: UUID; visit_id: UUID | None = None; test_ids: list[UUID] = Field(min_length=1, max_length=100)
    priority: str = "routine"; notes: str | None = None; auto_invoice: bool = False
class LabStatusUpdate(BaseModel): status: str
class LabResultEntry(BaseModel): order_item_id: UUID; value: str | None = None; unit: str | None = None; report_id: UUID | None = None
class LabResultsCreate(BaseModel): results: list[LabResultEntry] = Field(min_length=1, max_length=100); auto_invoice: bool = False
class LabResultResponse(BaseModel):
    id: UUID; order_item_id: UUID; value: str | None = None; unit: str | None = None; flag: str; resulted_by: UUID; resulted_at: datetime; report_id: UUID | None = None
    model_config = ConfigDict(from_attributes=True)
class LabOrderItemResponse(BaseModel):
    id: UUID; test_id: UUID; test_name: str; price: float; reference_range: str | None = None; unit: str | None = None; result: LabResultResponse | None = None
    model_config = ConfigDict(from_attributes=True)
class LabOrderResponse(BaseModel):
    id: UUID; clinic_id: UUID; patient_id: UUID; visit_id: UUID | None = None; ordered_by: UUID; status: str; priority: str; notes: str | None = None; created_at: datetime; items: list[LabOrderItemResponse]
    model_config = ConfigDict(from_attributes=True)
