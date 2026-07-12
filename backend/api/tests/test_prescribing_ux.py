"""Tests for the prescribing UX upgrade: frequent meds, favorites, structured
dosage, prescription templates, repeat-last, medicine search ranking, and the
branded Rx PDF/verify endpoint.

Follows the same throwaway-SQLite-per-file pattern as
test_prescription_lifecycle.py.
"""
import random
import sys
from datetime import date
from pathlib import Path

from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.main import app
from src.database import Base, get_db
from src.models import MedicineMaster
from src.security import limiter

TEST_DB_PATH = "./test_prescribing_ux.db"
TEST_DATABASE_URL = f"sqlite:///{TEST_DB_PATH}"

engine = create_engine(TEST_DATABASE_URL, connect_args={"check_same_thread": False})
async_engine = create_async_engine(
    TEST_DATABASE_URL.replace("sqlite:///", "sqlite+aiosqlite:///"), poolclass=NullPool
)
AsyncTestingSessionLocal = async_sessionmaker(bind=async_engine, expire_on_commit=False)


async def override_get_db():
    async with AsyncTestingSessionLocal() as db:
        yield db


def setup_function():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    app.dependency_overrides[get_db] = override_get_db
    # The slowapi limiter is a process-wide singleton; reset it so one test's
    # rate-limit assertions don't bleed into the next.
    limiter.reset()


def teardown_function():
    app.dependency_overrides.clear()
    limiter.reset()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()
    async_engine.sync_engine.dispose()
    import os
    if os.path.exists(TEST_DB_PATH):
        os.remove(TEST_DB_PATH)


def _register_doctor(client: TestClient, clinic_name: str | None = None) -> dict:
    phone = f"9{random.randint(100000000, 999999999)}"
    resp = client.post("/v1/auth/doctor/register", json={
        "name": "Dr. Rx UX",
        "phone": phone,
        "clinic_name": clinic_name or "Rx UX Clinic",
        "qualifications": "MBBS, MD",
        "specialization": "General Medicine",
        "registration_number": "MCI-12345",
    })
    assert resp.status_code == 200
    return resp.json()


def _setup_patient_and_visit(client: TestClient, headers: dict, clinic_id: str, doctor_id: str) -> tuple[str, str]:
    patient_resp = client.post("/v1/patients/", json={
        "clinic_id": clinic_id,
        "phone": f"98{random.randint(10000000, 99999999)}",
        "name": "Rx UX Patient",
    }, headers=headers)
    assert patient_resp.status_code == 201
    patient_id = patient_resp.json()["id"]

    visit_resp = client.post("/v1/visits", json={
        "clinic_id": clinic_id,
        "patient_id": patient_id,
        "doctor_id": doctor_id,
        "visit_date": str(date.today()),
        "chief_complaint": "Follow-up",
    }, headers=headers)
    assert visit_resp.status_code == 201
    return patient_id, visit_resp.json()["id"]


def _create_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id, items):
    resp = client.post("/v1/prescriptions/", json={
        "clinic_id": clinic_id,
        "visit_id": visit_id,
        "patient_id": patient_id,
        "doctor_id": doctor_id,
        "items": items,
    }, headers=headers)
    assert resp.status_code == 201
    return resp.json()


# ---------------------------------------------------------------------------
# Task 1: frequent meds + favorites
# ---------------------------------------------------------------------------

def test_frequent_medicines_returns_modal_regimen_per_doctor():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        # Amoxicillin prescribed 3x with the same regimen, once with a different one.
        for _ in range(3):
            _create_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id, [
                {"medicine_name": "Amoxicillin 500mg", "dosage": "1 cap", "frequency": "BD", "duration": "5 days", "route": "Oral"},
            ])
        _create_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id, [
            {"medicine_name": "Amoxicillin 500mg", "dosage": "1 cap", "frequency": "TDS", "duration": "7 days", "route": "Oral"},
        ])
        _create_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id, [
            {"medicine_name": "Paracetamol 500mg", "dosage": "1 tab", "frequency": "SOS", "duration": "3 days"},
        ])

        resp = client.get("/v1/prescriptions/frequent", headers=headers)
        assert resp.status_code == 200
        body = resp.json()
        by_name = {r["medicine_name"]: r for r in body}

        assert by_name["Amoxicillin 500mg"]["use_count"] == 4
        # Modal regimen must be the 3x-common one, not the 1x outlier.
        assert by_name["Amoxicillin 500mg"]["frequency"] == "BD"
        assert by_name["Amoxicillin 500mg"]["duration"] == "5 days"
        assert by_name["Paracetamol 500mg"]["use_count"] == 1
        # Most-prescribed first.
        assert body[0]["medicine_name"] == "Amoxicillin 500mg"


def test_frequent_medicines_isolated_per_doctor_and_clinic():
    with TestClient(app) as client:
        doctor_a = _register_doctor(client, "Clinic A")
        headers_a = {"Authorization": f"Bearer {doctor_a['access_token']}"}
        clinic_a, doctor_a_id = doctor_a["clinic_id"], doctor_a["id"]
        patient_a, visit_a = _setup_patient_and_visit(client, headers_a, clinic_a, doctor_a_id)
        _create_prescription(client, headers_a, clinic_a, patient_a, visit_a, doctor_a_id, [
            {"medicine_name": "Atorvastatin 10mg", "dosage": "1 tab", "frequency": "HS", "duration": "30 days"},
        ])

        doctor_b = _register_doctor(client, "Clinic B")
        headers_b = {"Authorization": f"Bearer {doctor_b['access_token']}"}

        resp_b = client.get("/v1/prescriptions/frequent", headers=headers_b)
        assert resp_b.status_code == 200
        assert resp_b.json() == []


def test_frequent_medicines_empty_history():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        resp = client.get("/v1/prescriptions/frequent", headers=headers)
        assert resp.status_code == 200
        assert resp.json() == []


def test_favorite_medicine_crud_and_upsert():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}

        create_resp = client.post("/v1/prescriptions/favorites", json={
            "medicine_name": "Azithromycin 500mg",
            "composition": "Azithromycin",
            "dosage": "1 tab",
            "frequency": "OD",
            "duration": "3 days",
            "route": "Oral",
        }, headers=headers)
        assert create_resp.status_code == 201
        favorite_id = create_resp.json()["id"]

        list_resp = client.get("/v1/prescriptions/favorites", headers=headers)
        assert list_resp.status_code == 200
        assert len(list_resp.json()) == 1
        assert list_resp.json()[0]["frequency"] == "OD"

        # Re-starring the same medicine updates the regimen instead of duplicating.
        update_resp = client.post("/v1/prescriptions/favorites", json={
            "medicine_name": "Azithromycin 500mg",
            "frequency": "BD",
            "duration": "5 days",
        }, headers=headers)
        assert update_resp.status_code == 201
        assert update_resp.json()["id"] == favorite_id
        assert update_resp.json()["frequency"] == "BD"

        list_resp_2 = client.get("/v1/prescriptions/favorites", headers=headers)
        assert len(list_resp_2.json()) == 1

        delete_resp = client.delete(f"/v1/prescriptions/favorites/{favorite_id}", headers=headers)
        assert delete_resp.status_code == 204

        list_resp_3 = client.get("/v1/prescriptions/favorites", headers=headers)
        assert list_resp_3.json() == []


def test_unstar_favorite_not_found_for_other_doctor():
    with TestClient(app) as client:
        doctor_a = _register_doctor(client, "Clinic A")
        headers_a = {"Authorization": f"Bearer {doctor_a['access_token']}"}
        create_resp = client.post("/v1/prescriptions/favorites", json={"medicine_name": "Ibuprofen"}, headers=headers_a)
        favorite_id = create_resp.json()["id"]

        doctor_b = _register_doctor(client, "Clinic B")
        headers_b = {"Authorization": f"Bearer {doctor_b['access_token']}"}
        resp = client.delete(f"/v1/prescriptions/favorites/{favorite_id}", headers=headers_b)
        assert resp.status_code == 404


# ---------------------------------------------------------------------------
# Task 2: structured dosage (timing/quantity persistence + vocab endpoint)
# ---------------------------------------------------------------------------

def test_dosage_options_returns_canonical_vocab():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        resp = client.get("/v1/prescriptions/dosage-options", headers=headers)
        assert resp.status_code == 200
        body = resp.json()
        assert "OD" in body["frequency"]
        assert "Oral" in body["route"]
        assert "After food" in body["timing"]


def test_prescription_item_persists_timing_and_quantity():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        order = _create_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id, [
            {
                "medicine_name": "Metformin 500mg",
                "dosage": "1 tab",
                "frequency": "BD",
                "duration": "30 days",
                "route": "Oral",
                "timing": "After food",
                "quantity": "60 tablets",
            },
        ])
        item = order["items"][0]
        assert item["timing"] == "After food"
        assert item["quantity"] == "60 tablets"

        fetched = client.get(f"/v1/prescriptions/{order['id']}", headers=headers).json()
        assert fetched["items"][0]["timing"] == "After food"
        assert fetched["items"][0]["quantity"] == "60 tablets"


# ---------------------------------------------------------------------------
# Task 3: templates + repeat-last
# ---------------------------------------------------------------------------

def test_doctor_register_seeds_default_templates():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        resp = client.get("/v1/prescriptions/templates", headers=headers)
        assert resp.status_code == 200
        names = {t["name"] for t in resp.json()}
        assert names == {"Fever", "Cold & Cough", "Diabetes", "Hypertension"}
        # Seeded templates are clinic-wide (doctor_id null), not personal.
        assert all(t["doctor_id"] is None for t in resp.json())


def test_template_crud_and_apply_produces_draft_items():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        create_resp = client.post("/v1/prescriptions/templates", json={
            "name": "Custom Migraine Protocol",
            "condition": "Migraine",
            "items": [
                {"medicine_name": "Sumatriptan 50mg", "dosage": "1 tab", "frequency": "STAT", "duration": "1 day", "route": "Oral"},
            ],
        }, headers=headers)
        assert create_resp.status_code == 201
        template_id = create_resp.json()["id"]

        update_resp = client.patch(f"/v1/prescriptions/templates/{template_id}", json={
            "name": "Custom Migraine Protocol v2",
        }, headers=headers)
        assert update_resp.status_code == 200
        assert update_resp.json()["name"] == "Custom Migraine Protocol v2"

        apply_resp = client.post(
            f"/v1/prescriptions/templates/{template_id}/apply",
            params={"visit_id": visit_id, "patient_id": patient_id},
            headers=headers,
        )
        assert apply_resp.status_code == 201
        applied = apply_resp.json()
        assert applied["status"] == "draft"
        assert len(applied["items"]) == 1
        assert applied["items"][0]["medicine_name"] == "Sumatriptan 50mg"
        assert applied["items"][0]["frequency"] == "STAT"

        delete_resp = client.delete(f"/v1/prescriptions/templates/{template_id}", headers=headers)
        assert delete_resp.status_code == 204
        list_resp = client.get("/v1/prescriptions/templates", headers=headers)
        assert template_id not in {t["id"] for t in list_resp.json()}


def test_repeat_last_clones_most_recent_order_as_draft():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id_1 = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        original = _create_prescription(client, headers, clinic_id, patient_id, visit_id_1, doctor_id, [
            {"medicine_name": "Amlodipine 5mg", "dosage": "1 tab", "frequency": "OD", "duration": "30 days", "route": "Oral"},
        ])
        sign_resp = client.patch(f"/v1/prescriptions/{original['id']}/sign", headers=headers)
        assert sign_resp.status_code == 200

        # New visit today; repeat-last should clone into a draft attached to it.
        visit_resp = client.post("/v1/visits", json={
            "clinic_id": clinic_id, "patient_id": patient_id, "doctor_id": doctor_id,
            "visit_date": str(date.today()), "chief_complaint": "Chronic follow-up",
        }, headers=headers)
        visit_id_2 = visit_resp.json()["id"]

        repeat_resp = client.post(
            "/v1/prescriptions/repeat-last",
            params={"patient_id": patient_id, "visit_id": visit_id_2},
            headers=headers,
        )
        assert repeat_resp.status_code == 201
        cloned = repeat_resp.json()
        assert cloned["status"] == "draft"
        assert cloned["visit_id"] == visit_id_2
        assert len(cloned["items"]) == 1
        assert cloned["items"][0]["medicine_name"] == "Amlodipine 5mg"


def test_repeat_last_404_when_no_prior_prescription():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        resp = client.post(
            "/v1/prescriptions/repeat-last",
            params={"patient_id": patient_id, "visit_id": visit_id},
            headers=headers,
        )
        assert resp.status_code == 404


# ---------------------------------------------------------------------------
# Task 4: medicine search ranking
# ---------------------------------------------------------------------------

async def _seed_medicines():
    async with AsyncTestingSessionLocal() as db:
        db.add_all([
            MedicineMaster(id=1, name="Paracetamol 500mg", short_composition1="Paracetamol (500mg)", short_composition2=None),
            MedicineMaster(id=2, name="Crocin Advance", short_composition1="Paracetamol (500mg)", short_composition2=None),
            MedicineMaster(id=3, name="Xyzocin Paracet", short_composition1="Some Other Salt (10mg)", short_composition2=None),
            MedicineMaster(id=4, name="Paracetamol Plus", short_composition1="Paracetamol (250mg)", short_composition2="Caffeine (25mg)"),
            MedicineMaster(id=5, name="ZZZ Tablet", short_composition1="Unrelated", short_composition2="Paracetamol (100mg)"),
            MedicineMaster(id=6, name="Discontinued Paracetamol", short_composition1="Paracetamol (500mg)", short_composition2=None, Is_discontinued=True),
        ])
        await db.commit()


def test_medicine_search_ranks_name_prefix_above_composition_match():
    import asyncio
    with TestClient(app) as client:
        asyncio.run(_seed_medicines())
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}

        resp = client.get("/v1/medicines/search", params={"q": "Paracetamol"}, headers=headers)
        assert resp.status_code == 200
        names = [m["name"] for m in resp.json()]

        # Exact/prefix name match ranks first...
        assert names[0] == "Paracetamol 500mg"
        assert names[1] == "Paracetamol Plus"
        # ...ahead of a pure composition2 match (ZZZ Tablet) and a substring
        # match in the middle of the name (Xyzocin Paracet).
        assert names.index("Paracetamol 500mg") < names.index("ZZZ Tablet")
        assert names.index("Paracetamol Plus") < names.index("ZZZ Tablet")
        # Discontinued medicines are filtered out entirely.
        assert "Discontinued Paracetamol" not in names

        # composition2-only match still found.
        assert "ZZZ Tablet" in names


def test_medicine_search_still_capped_at_20():
    import asyncio

    async def _seed_many():
        async with AsyncTestingSessionLocal() as db:
            db.add_all([
                MedicineMaster(id=100 + i, name=f"Ibuprofen Variant {i}", short_composition1="Ibuprofen (400mg)")
                for i in range(30)
            ])
            await db.commit()

    with TestClient(app) as client:
        asyncio.run(_seed_many())
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        resp = client.get("/v1/medicines/search", params={"q": "Ibuprofen"}, headers=headers)
        assert resp.status_code == 200
        assert len(resp.json()) == 20


# ---------------------------------------------------------------------------
# Task 5: branded Rx PDF + verify endpoint
# ---------------------------------------------------------------------------

def test_download_returns_branded_pdf_and_differs_signed_vs_draft():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        order = _create_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id, [
            {"medicine_name": "Vitamin D3", "dosage": "1 sachet", "frequency": "Weekly", "duration": "8 weeks", "route": "Oral"},
        ])

        draft_resp = client.get(f"/v1/prescriptions/{order['id']}/download", headers=headers)
        assert draft_resp.status_code == 200
        assert draft_resp.headers["content-type"] == "application/pdf"
        assert draft_resp.content[:4] == b"%PDF"
        draft_bytes = draft_resp.content

        sign_resp = client.patch(f"/v1/prescriptions/{order['id']}/sign", headers=headers)
        assert sign_resp.status_code == 200

        signed_resp = client.get(f"/v1/prescriptions/{order['id']}/download", headers=headers)
        assert signed_resp.status_code == 200
        assert signed_resp.content[:4] == b"%PDF"
        # Signed and draft PDFs must render different content (signature block vs draft watermark).
        assert signed_resp.content != draft_bytes


def test_verify_endpoint_reports_status_and_no_tamper_when_untouched():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        order = _create_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id, [
            {"medicine_name": "Cetirizine 10mg", "dosage": "1 tab", "frequency": "OD", "duration": "5 days"},
        ])

        draft_verify = client.get(f"/v1/prescriptions/{order['id']}/verify")
        assert draft_verify.status_code == 200
        assert draft_verify.json()["status"] == "draft"
        assert draft_verify.json()["signed"] is False

        client.patch(f"/v1/prescriptions/{order['id']}/sign", headers=headers)

        # No auth required — this is the endpoint the public QR code links to.
        signed_verify = client.get(f"/v1/prescriptions/{order['id']}/verify")
        assert signed_verify.status_code == 200
        body = signed_verify.json()
        assert body["status"] == "signed"
        assert body["signed"] is True
        assert body["tamper_detected"] is False


def test_verify_unknown_order_404s():
    import uuid
    with TestClient(app) as client:
        resp = client.get(f"/v1/prescriptions/{uuid.uuid4()}/verify")
        assert resp.status_code == 404


def test_verify_endpoint_response_contains_no_phi():
    """The public /verify response must never carry patient or medicine
    details — only integrity/status metadata. Asserts the exact key set
    rather than just "some fields are missing", so a future field addition
    that accidentally includes PHI fails loudly."""
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)

        order = _create_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id, [
            {"medicine_name": "Sertraline 50mg", "dosage": "1 tab", "frequency": "OD", "duration": "30 days"},
        ])
        client.patch(f"/v1/prescriptions/{order['id']}/sign", headers=headers)

        resp = client.get(f"/v1/prescriptions/{order['id']}/verify")
        assert resp.status_code == 200
        body = resp.json()

        assert set(body.keys()) == {
            "order_id", "status", "version", "signed", "signed_at", "tamper_detected",
        }
        # Belt-and-braces: no medicine name, patient id, or doctor id anywhere
        # in the serialized response body.
        raw = resp.text
        assert "Sertraline" not in raw
        assert patient_id not in raw
        assert doctor_id not in raw


def test_verify_endpoint_is_rate_limited():
    with TestClient(app) as client:
        doctor = _register_doctor(client)
        headers = {"Authorization": f"Bearer {doctor['access_token']}"}
        clinic_id, doctor_id = doctor["clinic_id"], doctor["id"]
        patient_id, visit_id = _setup_patient_and_visit(client, headers, clinic_id, doctor_id)
        order = _create_prescription(client, headers, clinic_id, patient_id, visit_id, doctor_id, [
            {"medicine_name": "Metoprolol 25mg", "dosage": "1 tab", "frequency": "BD", "duration": "30 days"},
        ])
        order_id = order["id"]

        for _ in range(10):
            resp = client.get(f"/v1/prescriptions/{order_id}/verify")
            assert resp.status_code == 200

        # 11th request within the same minute, from the same client, is capped.
        limited = client.get(f"/v1/prescriptions/{order_id}/verify")
        assert limited.status_code == 429
