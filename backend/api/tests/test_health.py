"""Liveness/readiness probe tests.

/health is a static liveness signal; /ready pings the DB and must return 503
when the DB is unreachable so a load balancer / Fly health check gates traffic
on real DB reachability (and must not leak the DB error to the caller).
"""
import sys
from pathlib import Path

from fastapi.testclient import TestClient

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.database import get_db
from src.main import app

client = TestClient(app)


class _OkDb:
    async def execute(self, *a, **k):
        return None


class _BrokenDb:
    async def execute(self, *a, **k):
        raise RuntimeError("could not connect to db.internal:5432")


def test_health_is_ok():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"


def test_ready_200_when_db_up():
    async def _override():
        yield _OkDb()

    app.dependency_overrides[get_db] = _override
    try:
        r = client.get("/ready")
        assert r.status_code == 200
        assert r.json()["status"] == "ready"
    finally:
        app.dependency_overrides.pop(get_db, None)


def test_ready_503_when_db_down_without_leaking_error():
    async def _override():
        yield _BrokenDb()

    app.dependency_overrides[get_db] = _override
    try:
        r = client.get("/ready")
        assert r.status_code == 503
        assert r.json()["status"] == "not_ready"
        # The DB host / raw error must not be exposed to the caller.
        assert "db.internal" not in r.text
    finally:
        app.dependency_overrides.pop(get_db, None)
