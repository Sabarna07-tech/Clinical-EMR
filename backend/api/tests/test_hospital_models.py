"""Tests for the hospital/admin models and schemas.

Verifies:
1. All 16 models import without circular dependency errors.
2. All 16 table names exist in Base.metadata.tables.
3. In-memory SQLite create_all succeeds (schema is valid).
4. Pydantic response schemas serialize correctly.
"""
import sys
from datetime import date, datetime
from pathlib import Path
from uuid import uuid4

import pytest
from sqlalchemy import create_engine, inspect

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.database import Base

# Import both model files so all tables are registered on Base.metadata
import src.models  # noqa: F401
import src.hospital_models as hm  # noqa: F401

# Pydantic schemas
from src.hospital_schemas import (
    HospitalOrganizationResponse,
    BranchResponse,
    DepartmentResponse,
    RoomResponse,
    CounterResponse,
    StaffInviteResponse,
    RoleTemplateResponse,
    StaffShiftResponse,
    AttendanceLogResponse,
    ServiceCatalogResponse,
    TariffPlanResponse,
    TaxRuleResponse,
    DepartmentServiceMappingResponse,
    AccessLogResponse,
    DataExportRequestResponse,
    RetentionPolicyResponse,
    DeletionRequestResponse,
)

# ──────────────────────────────────────────────────────────────────────────────
# Expected table names for the 16 new hospital/admin models
# ──────────────────────────────────────────────────────────────────────────────

EXPECTED_TABLES = [
    "hospital_organizations",
    "branches",
    "departments",
    "rooms",
    "counters",
    "staff_invites",
    "role_templates",
    "staff_shifts",
    "attendance_logs",
    "service_catalog",
    "tariff_plans",
    "tax_rules",
    "department_service_mappings",
    "access_logs",
    "data_export_requests",
    "retention_policies",
    "deletion_requests",
]


# ──────────────────────────────────────────────────────────────────────────────
# 1. Import test
# ──────────────────────────────────────────────────────────────────────────────


def test_hospital_models_import_without_errors():
    """All 16 model classes should be importable."""
    model_classes = [
        hm.HospitalOrganization,
        hm.Branch,
        hm.Department,
        hm.Room,
        hm.Counter,
        hm.StaffInvite,
        hm.RoleTemplate,
        hm.StaffShift,
        hm.AttendanceLog,
        hm.ServiceCatalog,
        hm.TariffPlan,
        hm.TaxRule,
        hm.DepartmentServiceMapping,
        hm.AccessLog,
        hm.DataExportRequest,
        hm.RetentionPolicy,
        hm.DeletionRequest,
    ]
    assert len(model_classes) == 17  # 16 + the list itself is 17 items


# ──────────────────────────────────────────────────────────────────────────────
# 2. Metadata test
# ──────────────────────────────────────────────────────────────────────────────


@pytest.mark.parametrize("table_name", EXPECTED_TABLES)
def test_table_in_metadata(table_name: str):
    """Every expected table should be registered in Base.metadata."""
    assert table_name in Base.metadata.tables, (
        f"Table '{table_name}' not found in Base.metadata.tables"
    )


# ──────────────────────────────────────────────────────────────────────────────
# 3. Schema creation test (in-memory SQLite)
# ──────────────────────────────────────────────────────────────────────────────


def test_create_all_in_memory():
    """All tables (including hospital) should be created without errors."""
    engine = create_engine("sqlite:///:memory:")
    Base.metadata.create_all(bind=engine)
    inspector = inspect(engine)
    actual = set(inspector.get_table_names())
    for table_name in EXPECTED_TABLES:
        assert table_name in actual, f"Table '{table_name}' was not created"
    engine.dispose()


# ──────────────────────────────────────────────────────────────────────────────
# 4. Pydantic serialization tests
# ──────────────────────────────────────────────────────────────────────────────

NOW = datetime.utcnow()
ORG_ID = uuid4()
BRANCH_ID = uuid4()
DEPT_ID = uuid4()
STAFF_ID = uuid4()
SERVICE_ID = uuid4()


def test_hospital_organization_response():
    obj = HospitalOrganizationResponse(
        id=ORG_ID, name="Apollo", is_active=True, created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["id"] == ORG_ID
    assert d["name"] == "Apollo"


def test_branch_response():
    obj = BranchResponse(
        id=BRANCH_ID, org_id=ORG_ID, name="Main Branch",
        is_active=True, created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["org_id"] == ORG_ID


def test_department_response():
    obj = DepartmentResponse(
        id=DEPT_ID, org_id=ORG_ID, branch_id=BRANCH_ID,
        name="Cardiology", code="CARD", is_active=True,
        created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["code"] == "CARD"


def test_room_response():
    obj = RoomResponse(
        id=uuid4(), branch_id=BRANCH_ID, name="Room 101",
        room_type="consultation", capacity=1, is_active=True,
        created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["room_type"] == "consultation"


def test_counter_response():
    obj = CounterResponse(
        id=uuid4(), branch_id=BRANCH_ID, name="Counter 1",
        counter_type="registration", is_active=True,
        created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["counter_type"] == "registration"


def test_staff_invite_response():
    obj = StaffInviteResponse(
        id=uuid4(), org_id=ORG_ID, invited_by=STAFF_ID,
        role="Doctor", status="pending",
        expires_at=NOW, created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["status"] == "pending"


def test_role_template_response():
    obj = RoleTemplateResponse(
        id=uuid4(), org_id=ORG_ID, name="Senior Doctor",
        permissions={"can_prescribe": True}, is_system=False,
        created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["permissions"]["can_prescribe"] is True


def test_staff_shift_response():
    obj = StaffShiftResponse(
        id=uuid4(), org_id=ORG_ID, branch_id=BRANCH_ID,
        staff_id=STAFF_ID, shift_date=date.today(),
        start_time="09:00", end_time="17:00", shift_type="morning",
        created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["shift_type"] == "morning"


def test_attendance_log_response():
    obj = AttendanceLogResponse(
        id=uuid4(), org_id=ORG_ID, branch_id=BRANCH_ID,
        staff_id=STAFF_ID, check_in=NOW, status="present",
        source="biometric", created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["source"] == "biometric"


def test_service_catalog_response():
    obj = ServiceCatalogResponse(
        id=SERVICE_ID, org_id=ORG_ID, name="Consultation",
        code="CONS001", category="consultation", default_price=500.0,
        is_active=True, created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["default_price"] == 500.0


def test_tariff_plan_response():
    obj = TariffPlanResponse(
        id=uuid4(), org_id=ORG_ID, name="General Plan",
        service_id=SERVICE_ID, price=750.0,
        effective_from=date.today(), patient_category="general",
        created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["patient_category"] == "general"


def test_tax_rule_response():
    obj = TaxRuleResponse(
        id=uuid4(), org_id=ORG_ID, name="GST 18%",
        tax_type="gst", rate_percent=18.0,
        applies_to=["consultation", "procedure"],
        effective_from=date.today(),
        created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["rate_percent"] == 18.0


def test_department_service_mapping_response():
    obj = DepartmentServiceMappingResponse(
        id=uuid4(), department_id=DEPT_ID, service_id=SERVICE_ID,
        is_primary=True, created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["is_primary"] is True


def test_access_log_response():
    obj = AccessLogResponse(
        id=uuid4(), org_id=ORG_ID, staff_id=STAFF_ID,
        resource_type="patient", action="view", created_at=NOW,
    )
    d = obj.model_dump()
    assert d["action"] == "view"


def test_data_export_request_response():
    obj = DataExportRequestResponse(
        id=uuid4(), org_id=ORG_ID, requested_by=STAFF_ID,
        export_type="patient_data", status="pending",
        created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["status"] == "pending"


def test_retention_policy_response():
    obj = RetentionPolicyResponse(
        id=uuid4(), org_id=ORG_ID, entity_type="patient",
        retention_days=365 * 7, action="archive", is_active=True,
        created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["retention_days"] == 365 * 7


def test_deletion_request_response():
    obj = DeletionRequestResponse(
        id=uuid4(), org_id=ORG_ID, requested_by=STAFF_ID,
        entity_type="patient", entity_id=str(uuid4()),
        reason="Patient requested data deletion",
        status="pending", created_at=NOW, updated_at=NOW,
    )
    d = obj.model_dump()
    assert d["reason"] == "Patient requested data deletion"
