"""Tests for admin API access controls and operations."""
import sys
from pathlib import Path
from uuid import uuid4
import pytest
from fastapi.testclient import TestClient

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

import os

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

from src.database import Base, get_db

# Hermetic SQLite database for the admin suite. Deriving the engine URL from
# src.database.DATABASE_URL was fragile: when DATABASE_URL targets Postgres
# (asyncpg), the aiosqlite->sqlite rewrite missed it, so create_engine built an
# async driver that was then driven synchronously and create_all raised
# MissingGreenlet. A dedicated file plus a get_db override (async_sessionmaker +
# NullPool, seeded through the sync session) keeps the module independent of the
# ambient DATABASE_URL — the pattern the other test modules already use.
TEST_DB_PATH = "./test_admin_api.db"
sync_engine = create_engine(
    f"sqlite:///{TEST_DB_PATH}", connect_args={"check_same_thread": False}
)
SyncSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=sync_engine)

async_engine = create_async_engine(
    f"sqlite+aiosqlite:///{TEST_DB_PATH}", poolclass=NullPool
)
AsyncSessionLocal = async_sessionmaker(bind=async_engine, expire_on_commit=False)


async def override_get_db():
    async with AsyncSessionLocal() as db:
        yield db


from src.main import app
from src.models import Clinic, ClinicStaff
from src.hospital_models import HospitalOrganization, Branch, Department

client = TestClient(app)

@pytest.fixture(scope="module", autouse=True)
def setup_db():
    Base.metadata.drop_all(bind=sync_engine)
    Base.metadata.create_all(bind=sync_engine)
    app.dependency_overrides[get_db] = override_get_db
    db = SyncSessionLocal()

    # 1. Setup clinic
    clinic = Clinic(name="Admin Test Clinic", address="Admin Address")
    db.add(clinic)
    db.flush()

    # 2. Setup Hospital Org + Branch mapped to Clinic
    org = HospitalOrganization(name="Admin Test Org")
    db.add(org)
    db.flush()

    branch = Branch(org_id=org.id, clinic_id=clinic.id, name="Admin Test Branch")
    db.add(branch)
    db.flush()

    # 3. Setup Staff (1 doctor, 1 admin, 1 branch admin)
    doctor = ClinicStaff(
        clinic_id=clinic.id, role="Doctor", phone="0001112222", name="Dr. No Admin"
    )
    db.add(doctor)

    admin = ClinicStaff(
        clinic_id=clinic.id, role="Admin", phone="0001113333", name="Super Admin"
    )
    db.add(admin)

    branch_admin = ClinicStaff(
        clinic_id=clinic.id, role="FrontDesk", phone="0001114444", name="Branch Admin",
        permissions={"can_manage_branch_admin": True}
    )
    db.add(branch_admin)

    db.commit()
    db.close()

    yield

    # Teardown: drop the dedicated database and remove the file.
    app.dependency_overrides.pop(get_db, None)
    Base.metadata.drop_all(bind=sync_engine)
    sync_engine.dispose()
    async_engine.sync_engine.dispose()
    if os.path.exists(TEST_DB_PATH):
        os.remove(TEST_DB_PATH)


def get_token(phone: str) -> str:
    """Mock getting a token. The auth endpoint requires an OTP, so we generate a mock JWT if we wanted to.
    Wait, in the current test suite, they usually mock the dependency or use the auth API.
    Let's use the dependency override to mock get_current_staff_user.
    """
    pass

@pytest.fixture
def override_user(request):
    """Override get_current_staff_user dependency."""
    from src.security import get_current_staff_user
    db = SyncSessionLocal()
    phone = getattr(request, "param", "0001112222") # default to doctor
    user = db.query(ClinicStaff).filter(ClinicStaff.phone == phone).first()
    db.close()
    
    app.dependency_overrides[get_current_staff_user] = lambda: user
    yield user
    app.dependency_overrides.pop(get_current_staff_user, None)


@pytest.mark.parametrize("override_user", ["0001112222"], indirect=True)
def test_admin_api_blocks_doctors_without_permission(override_user):
    """A regular doctor without can_manage_branch_admin should get 403."""
    response = client.get("/v1/admin/departments")
    assert response.status_code == 403


@pytest.mark.parametrize("override_user", ["0001113333"], indirect=True)
def test_admin_api_allows_super_admin(override_user):
    """A user with role 'Admin' can access the APIs."""
    response = client.get("/v1/admin/departments")
    assert response.status_code == 200
    data = response.json()
    assert "items" in data
    assert data["total"] >= 0


@pytest.mark.parametrize("override_user", ["0001114444"], indirect=True)
def test_admin_api_allows_branch_admin(override_user):
    """A user with can_manage_branch_admin can access the APIs."""
    response = client.get("/v1/admin/departments")
    assert response.status_code == 200


@pytest.mark.parametrize("override_user", ["0001113333"], indirect=True)
def test_admin_api_department_crud(override_user):
    """Test full CRUD on departments."""
    # 1. Get org and branch
    db = SyncSessionLocal()
    branch = db.query(Branch).filter(Branch.name == "Admin Test Branch").first()
    org_id = branch.org_id
    branch_id = branch.id
    db.close()
    
    # 2. Create department
    payload = {
        "org_id": str(org_id),
        "branch_id": str(branch_id),
        "name": "Test Cardiology",
        "code": "CARD01"
    }
    response = client.post("/v1/admin/departments", json=payload)
    assert response.status_code == 201
    dept_id = response.json()["id"]
    
    # 3. List departments
    response = client.get("/v1/admin/departments")
    assert response.status_code == 200
    assert response.json()["total"] >= 1
    
    # 4. Update department
    update_payload = {
        "org_id": str(org_id),
        "branch_id": str(branch_id),
        "name": "Updated Cardiology",
        "code": "CARD02"
    }
    response = client.patch(f"/v1/admin/departments/{dept_id}", json=update_payload)
    assert response.status_code == 200
    assert response.json()["name"] == "Updated Cardiology"


@pytest.mark.parametrize("override_user", ["0001113333"], indirect=True)
def test_audit_log_created(override_user):
    """Test that creating a resource adds an audit log."""
    # 1. Get org and branch
    db = SyncSessionLocal()
    branch = db.query(Branch).filter(Branch.name == "Admin Test Branch").first()
    
    # 2. Create a room
    payload = {
        "branch_id": str(branch.id),
        "name": "Audit Test Room",
        "room_type": "consultation",
        "capacity": 1
    }
    response = client.post("/v1/admin/rooms", json=payload)
    assert response.status_code == 201
    
    # 3. Check audit log via API
    response = client.get("/v1/admin/compliance/access-logs?resource_type=Room&action=create")
    assert response.status_code == 200
    logs = response.json()["items"]
    assert len(logs) > 0
    assert logs[0]["resource_type"] == "Room"
    assert logs[0]["action"] == "create"

    db.close()


# ---------------------------------------------------------------------------
# Branch CRUD, staff invites, cross-org isolation, not-found, validation.
# ---------------------------------------------------------------------------

@pytest.mark.parametrize("override_user", ["0001113333"], indirect=True)
def test_admin_api_branch_crud(override_user):
    """Full CRUD on branches — the org-scoped counterpart to department CRUD
    above, previously untested even though it's a primary admin resource."""
    db = SyncSessionLocal()
    org = db.query(HospitalOrganization).filter(
        HospitalOrganization.name == "Admin Test Org"
    ).first()
    org_id = org.id
    db.close()

    payload = {"org_id": str(org_id), "name": "New Satellite Branch", "city": "Kolkata"}
    response = client.post("/v1/admin/branches", json=payload)
    assert response.status_code == 201
    branch_id = response.json()["id"]

    response = client.get("/v1/admin/branches")
    assert response.status_code == 200
    branch_ids = {item["id"] for item in response.json()["items"]}
    assert branch_id in branch_ids

    update_payload = {"org_id": str(org_id), "name": "Renamed Satellite Branch"}
    response = client.patch(f"/v1/admin/branches/{branch_id}", json=update_payload)
    assert response.status_code == 200
    assert response.json()["name"] == "Renamed Satellite Branch"


@pytest.mark.parametrize("override_user", ["0001113333"], indirect=True)
def test_admin_api_branch_not_found(override_user):
    """Updating a branch that doesn't exist (or isn't in this org) 404s rather
    than 500ing or silently no-op'ing."""
    response = client.patch(
        f"/v1/admin/branches/{uuid4()}",
        json={"org_id": str(uuid4()), "name": "Ghost Branch"},
    )
    assert response.status_code == 404


@pytest.mark.parametrize("override_user", ["0001113333"], indirect=True)
def test_admin_api_branch_validation_failure(override_user):
    """Missing a required field (name) is a 422, not a 500 or a silently
    accepted blank record."""
    db = SyncSessionLocal()
    org = db.query(HospitalOrganization).filter(
        HospitalOrganization.name == "Admin Test Org"
    ).first()
    org_id = org.id
    db.close()

    response = client.post("/v1/admin/branches", json={"org_id": str(org_id)})
    assert response.status_code == 422


@pytest.mark.parametrize("override_user", ["0001113333"], indirect=True)
def test_admin_api_cross_org_isolation(override_user):
    """An admin authenticated against Org A must never see or modify Org B's
    branches — the admin-side equivalent of clinic_id tenant isolation."""
    db = SyncSessionLocal()
    other_org = HospitalOrganization(name="Rival Health Org")
    db.add(other_org)
    db.flush()
    other_clinic = Clinic(name="Rival Clinic")
    db.add(other_clinic)
    db.flush()
    other_branch = Branch(org_id=other_org.id, clinic_id=other_clinic.id, name="Rival Branch")
    db.add(other_branch)
    db.commit()
    other_branch_id = other_branch.id
    other_org_id = other_org.id
    db.close()

    # The other org's branch must not leak into this admin's branch list.
    response = client.get("/v1/admin/branches")
    assert response.status_code == 200
    branch_ids = {item["id"] for item in response.json()["items"]}
    assert str(other_branch_id) not in branch_ids

    # Nor can it be updated by ID — 404, not 403 (don't confirm it exists).
    response = client.patch(
        f"/v1/admin/branches/{other_branch_id}",
        json={"org_id": str(other_org_id), "name": "Hijacked"},
    )
    assert response.status_code == 404


@pytest.mark.parametrize("override_user", ["0001112222"], indirect=True)
def test_admin_api_branch_create_forbidden_for_doctor(override_user):
    """A plain Doctor (no admin permission) cannot create a branch."""
    db = SyncSessionLocal()
    org = db.query(HospitalOrganization).filter(
        HospitalOrganization.name == "Admin Test Org"
    ).first()
    org_id = org.id
    db.close()

    response = client.post(
        "/v1/admin/branches", json={"org_id": str(org_id), "name": "Should Not Exist"}
    )
    assert response.status_code == 403


@pytest.mark.parametrize("override_user", ["0001113333"], indirect=True)
def test_admin_api_staff_invite_crud(override_user):
    """Staff invite create + list happy path — staff lifecycle is an admin
    primary resource alongside branches/departments."""
    db = SyncSessionLocal()
    org = db.query(HospitalOrganization).filter(
        HospitalOrganization.name == "Admin Test Org"
    ).first()
    org_id = org.id
    db.close()

    payload = {"org_id": str(org_id), "phone": "9998887777", "role": "Nurse"}
    response = client.post("/v1/admin/invites", json=payload)
    assert response.status_code == 201
    invite_id = response.json()["id"]

    response = client.get("/v1/admin/invites")
    assert response.status_code == 200
    invite_ids = {item["id"] for item in response.json()["items"]}
    assert invite_id in invite_ids
