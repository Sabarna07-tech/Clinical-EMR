"""Storage-abstraction tests for report upload/download/delete (Phase 2a).

Covers:
* Direct backend units — LocalStorage round-trip and DispatchStorage scheme
  routing (legacy bare-path refs vs object ``supabase:`` refs).
* Endpoint round-trip against the real LocalStorage backend.
* Endpoint round-trip against an injected in-memory object backend (no network),
  asserting downloads stream identical bytes and stay clinic-isolated.
* Back-compat: a row holding a bare local path (old format) still downloads.
"""
import sys
from datetime import timedelta
from pathlib import Path
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, select
from sqlalchemy.orm import sessionmaker
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import NullPool

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.database import Base, get_db
from src.main import app
from src.security import create_access_token
from src.models import Clinic, ClinicStaff, Patient, ReportRecord
from src.storage import DispatchStorage, LocalStorage, StorageBackend, get_storage

TEST_DB_PATH = "./test_reports_storage.db"
TEST_DATABASE_URL = f"sqlite:///{TEST_DB_PATH}"

sync_engine = create_engine(TEST_DATABASE_URL, connect_args={"check_same_thread": False})
SyncSession = sessionmaker(autocommit=False, autoflush=False, bind=sync_engine)
async_engine = create_async_engine(
    TEST_DATABASE_URL.replace("sqlite:///", "sqlite+aiosqlite:///"), poolclass=NullPool
)
AsyncSession = async_sessionmaker(bind=async_engine, expire_on_commit=False)


async def _override_get_db():
    async with AsyncSession() as db:
        yield db


client = TestClient(app)


# ── In-memory object backend (mimics Supabase Storage without a network) ──────

class FakeObjectStorage(StorageBackend):
    """Object backend that keeps blobs in memory and emits object-scheme refs."""

    def __init__(self) -> None:
        self.blobs: dict[str, bytes] = {}

    def save(self, key: str, content: bytes, content_type: str | None = None) -> str:
        ref = f"supabase:reports/{key}"
        self.blobs[ref] = content
        return ref

    def load(self, ref: str) -> bytes:
        return self.blobs[ref]

    def delete(self, ref: str) -> None:
        self.blobs.pop(ref, None)

    # local_path inherits the default (None) → router streams through the app.


@pytest.fixture()
def env(tmp_path):
    """Fresh schema + two clinics/doctors + a patient; get_db overridden."""
    Base.metadata.drop_all(bind=sync_engine)
    Base.metadata.create_all(bind=sync_engine)
    app.dependency_overrides[get_db] = _override_get_db

    s = SyncSession()
    clinic_a = Clinic(id=uuid4(), name="Clinic A")
    clinic_b = Clinic(id=uuid4(), name="Clinic B")
    doc_a = ClinicStaff(id=uuid4(), clinic_id=clinic_a.id, phone="+1500000001",
                        name="Dr A", role="Doctor", is_active=True)
    doc_b = ClinicStaff(id=uuid4(), clinic_id=clinic_b.id, phone="+1500000002",
                        name="Dr B", role="Doctor", is_active=True)
    patient = Patient(id=uuid4(), clinic_id=clinic_a.id, name="Pat A", phone="+1500000009")
    s.add_all([clinic_a, clinic_b, doc_a, doc_b, patient])
    s.commit()

    def token(staff_id, clinic_id):
        return create_access_token(
            {"sub": str(staff_id), "sub_type": "staff", "clinic_id": str(clinic_id),
             "role": "Doctor"},
            expires_delta=timedelta(minutes=15),
        )

    ctx = {
        "clinic_a": clinic_a.id, "clinic_b": clinic_b.id,
        "patient": patient.id,
        "auth_a": {"Authorization": f"Bearer {token(doc_a.id, clinic_a.id)}"},
        "auth_b": {"Authorization": f"Bearer {token(doc_b.id, clinic_b.id)}"},
        "tmp": tmp_path,
    }
    yield ctx

    app.dependency_overrides.pop(get_storage, None)
    app.dependency_overrides.pop(get_db, None)
    Base.metadata.drop_all(bind=sync_engine)
    sync_engine.dispose()
    async_engine.sync_engine.dispose()
    if Path(TEST_DB_PATH).exists():
        try:
            Path(TEST_DB_PATH).unlink()
        except OSError:
            pass


def _use_local_storage(tmp_path):
    """Override get_storage with a real LocalStorage rooted at a temp dir."""
    local = LocalStorage(root=tmp_path / "reports")

    def _factory():
        raise AssertionError("object backend must not be built for local refs")

    app.dependency_overrides[get_storage] = lambda: DispatchStorage(
        local, local=local, object_factory=_factory
    )
    return local


def _upload(ctx, headers, body=b"%PDF-1.4 lab result bytes"):
    resp = client.post(
        "/v1/reports/",
        data={"patient_id": str(ctx["patient"]), "report_type": "lab", "title": "CBC"},
        files={"file": ("cbc.pdf", body, "application/pdf")},
        headers=headers,
    )
    return resp


# ── Direct backend units ──────────────────────────────────────────────────────

def test_local_storage_round_trip(tmp_path):
    backend = LocalStorage(root=tmp_path)
    ref = backend.save("abc.pdf", b"hello", "application/pdf")
    assert backend.local_path(ref) is not None
    assert backend.load(ref) == b"hello"
    backend.delete(ref)
    assert backend.local_path(ref) is None


def test_dispatch_routes_by_ref_scheme(tmp_path):
    local = LocalStorage(root=tmp_path)
    obj = FakeObjectStorage()
    dispatch = DispatchStorage(local, local=local, object_factory=lambda: obj)

    obj_ref = obj.save("x.pdf", b"remote", "application/pdf")
    assert obj_ref.startswith("supabase:")
    assert dispatch.load(obj_ref) == b"remote"        # routed to object backend
    assert dispatch.local_path(obj_ref) is None

    local_ref = local.save("y.pdf", b"ondisk")
    assert dispatch.load(local_ref) == b"ondisk"      # bare path routed to local
    assert dispatch.local_path(local_ref) is not None


# ── Endpoint round-trips ──────────────────────────────────────────────────────

def test_upload_download_delete_local(env):
    _use_local_storage(env["tmp"])
    body = b"%PDF-1.4 local round trip"

    up = _upload(env, env["auth_a"], body)
    assert up.status_code == 201, up.text
    report_id = up.json()["id"]
    assert "file_path" not in up.json()  # never leak the storage ref to clients

    # The row stores an opaque ref.
    s = SyncSession()
    row = s.execute(select(ReportRecord).filter(ReportRecord.id == UUID(report_id))).scalars().first()
    assert row.file_path
    s.close()

    dl = client.get(f"/v1/reports/{report_id}/download", headers=env["auth_a"])
    assert dl.status_code == 200
    assert dl.content == body

    de = client.delete(f"/v1/reports/{report_id}", headers=env["auth_a"])
    assert de.status_code == 204
    gone = client.get(f"/v1/reports/{report_id}/download", headers=env["auth_a"])
    assert gone.status_code == 404


def test_object_backend_upload_download_delete(env):
    fake = FakeObjectStorage()
    app.dependency_overrides[get_storage] = lambda: fake
    body = b"%PDF-1.4 object storage bytes"

    up = _upload(env, env["auth_a"], body)
    assert up.status_code == 201, up.text
    report_id = up.json()["id"]

    # Bytes are in the object backend, not on local disk.
    assert any(v == body for v in fake.blobs.values())
    ref = next(iter(fake.blobs))
    assert ref.startswith("supabase:")

    dl = client.get(f"/v1/reports/{report_id}/download", headers=env["auth_a"])
    assert dl.status_code == 200
    assert dl.content == body

    de = client.delete(f"/v1/reports/{report_id}", headers=env["auth_a"])
    assert de.status_code == 204
    assert fake.blobs == {}  # best-effort delete reclaimed the object


def test_download_enforces_clinic_isolation(env):
    fake = FakeObjectStorage()
    app.dependency_overrides[get_storage] = lambda: fake

    up = _upload(env, env["auth_a"], b"%PDF-1.4 secret")
    assert up.status_code == 201
    report_id = up.json()["id"]

    # A doctor from another clinic must not read this report.
    cross = client.get(f"/v1/reports/{report_id}/download", headers=env["auth_b"])
    assert cross.status_code == 404


def test_backcompat_bare_local_path_downloads(env):
    """A legacy row whose file_path is a bare local path still downloads."""
    _use_local_storage(env["tmp"])

    legacy_file = env["tmp"] / "legacy_report.pdf"
    legacy_bytes = b"%PDF-1.4 legacy on disk"
    legacy_file.write_bytes(legacy_bytes)

    s = SyncSession()
    row = ReportRecord(
        id=uuid4(), clinic_id=env["clinic_a"], patient_id=env["patient"],
        report_type="lab", title="Legacy", file_path=str(legacy_file),
        file_name="legacy.pdf", mime_type="application/pdf", is_deleted=False,
    )
    s.add(row)
    s.commit()
    report_id = str(row.id)
    s.close()

    dl = client.get(f"/v1/reports/{report_id}/download", headers=env["auth_a"])
    assert dl.status_code == 200
    assert dl.content == legacy_bytes
