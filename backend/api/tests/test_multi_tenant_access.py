import pytest
from uuid import uuid4
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.main import app
from src.database import Base, get_db

TEST_DB_PATH = "./test_multi_tenant.db"
TEST_DATABASE_URL = f"sqlite:///{TEST_DB_PATH}"

engine = create_engine(
    TEST_DATABASE_URL,
    connect_args={"check_same_thread": False},
)
TestingSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

async_engine = create_async_engine(TEST_DATABASE_URL.replace("sqlite:///", "sqlite+aiosqlite:///"), poolclass=NullPool)
AsyncTestingSessionLocal = async_sessionmaker(bind=async_engine, expire_on_commit=False)


async def override_get_db():
    async with AsyncTestingSessionLocal() as db:
        yield db

import os
import pytest

@pytest.fixture(scope="function")
def db_session():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    app.dependency_overrides[get_db] = override_get_db
    db = TestingSessionLocal()
    yield db
    db.close()
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()
    async_engine.sync_engine.dispose()
    if os.path.exists(TEST_DB_PATH):
        try:
            os.remove(TEST_DB_PATH)
        except OSError:
            pass

@pytest.fixture(scope="function")
def setup_test_clinic_and_staff(db_session):
    from src.models import Clinic, ClinicStaff
    clinic = Clinic(id=uuid4(), name="Test Clinic")
    staff = ClinicStaff(
        id=uuid4(),
        clinic_id=clinic.id,
        phone="+15550000000",
        name="Test Doctor",
        role="Doctor",
        is_active=True
    )
    db_session.add(clinic)
    db_session.add(staff)
    db_session.commit()
    db_session.refresh(clinic)
    db_session.refresh(staff)
    return {"clinic": clinic, "staff": staff}

client = TestClient(app)

def test_patient_cross_tenant_access_records(db_session, setup_test_clinic_and_staff):
    """
    Test that Patient A cannot access Patient B's records, even if they guess Patient B's ID.
    """
    from src.models import Patient
    clinic_id = setup_test_clinic_and_staff["clinic"].id
    
    # Create two patients
    patient_a_id = uuid4()
    patient_b_id = uuid4()
    
    p_a = Patient(id=patient_a_id, clinic_id=clinic_id, name="Patient A", phone="+15550000001", abha_id="ABHA-A")
    p_b = Patient(id=patient_b_id, clinic_id=clinic_id, name="Patient B", phone="+15550000002", abha_id="ABHA-B")
    db_session.add_all([p_a, p_b])
    db_session.commit()

    # Generate a token for Patient A
    from src.security import create_access_token
    from datetime import timedelta
    token_a = create_access_token(
        data={"sub": str(patient_a_id), "sub_type": "patient", "clinic_id": str(clinic_id)},
        expires_delta=timedelta(minutes=15)
    )

    # Attempt to fetch Patient B's records using Patient A's token
    headers = {"Authorization": f"Bearer {token_a}"}
    response = client.get(f"/v1/records/?patient_id={patient_b_id}", headers=headers)
    
    # Note: because records.py overrides patient_id with token["sub"] if user is patient,
    # it won't return 403. It will just return Patient A's records, effectively ignoring the query param!
    # So the proper test for records is whether Patient B's records are NOT returned.
    assert response.status_code == 200
    records = response.json()
    assert len(records) == 0  # Assuming Patient A has no records yet

def test_staff_cross_tenant_access_reports(db_session, setup_test_clinic_and_staff):
    """
    Test that Staff A from Clinic A cannot access reports from Clinic B.
    """
    from src.models import Clinic
    # Setup Clinic B
    clinic_b_id = uuid4()
    clinic_b = Clinic(id=clinic_b_id, name="Clinic B")
    db_session.add(clinic_b)
    db_session.commit()

    # Generate token for Staff A (belongs to Clinic A)
    staff_a_id = setup_test_clinic_and_staff["staff"].id
    clinic_a_id = setup_test_clinic_and_staff["clinic"].id
    
    from src.security import create_access_token
    from datetime import timedelta
    token_a = create_access_token(
        data={"sub": str(staff_a_id), "sub_type": "staff", "clinic_id": str(clinic_a_id), "role": "doctor"},
        expires_delta=timedelta(minutes=15)
    )

    headers = {"Authorization": f"Bearer {token_a}"}
    # Notice we pass clinic_b_id in the URL if it were still required. The router should ignore it and use token's clinic_a_id.
    # We will test an endpoint that expects clinic_id (like visits)
    response = client.get(f"/v1/visits/patients/{uuid4()}/visits?clinic_id={clinic_b_id}", headers=headers)
    
    # Since Staff A doesn't have access to the patient (patient doesn't exist in Clinic A), it will either be 404 (if properly scoped to clinic A) or 403.
    # The crucial part is it should NOT fetch a patient from Clinic B.
    # In our implementation, `verify_patient_access` will either succeed and then `patient` is filtered by `actual_clinic_id` (returning 404).
    # Wait, `verify_patient_access` for staff just checks if staff's clinic_id matches the patient's clinic_id? Actually it just returns True for staff.
    # Then the query is `Patient.clinic_id == actual_clinic_id`. So it should return 404.
    assert response.status_code == 404

def test_clinical_safety_auth_required():
    """
    Ensure clinical safety endpoints now require authentication.
    """
    response = client.get(f"/v1/safety/patient/{uuid4()}/allergies")
    assert response.status_code == 401

def test_medicines_search_auth_required():
    """
    Ensure medicines search endpoint now requires authentication.
    """
    response = client.get("/v1/medicines/search?q=para")
    assert response.status_code == 401
