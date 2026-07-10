"""JWT bearer auth for the standalone AI service.

Run with backend/api's existing .venv (fastapi/pydantic/PyJWT are already
installed there; this service has no venv of its own):
    cd backend/ai-service
    ../api/.venv/Scripts/python.exe -m pytest tests/ -q
"""
import os
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

import jwt
import pytest

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

# JWT_SECRET must be set BEFORE src.security is first imported (it reads the
# env var once, at import time) so tests can mint tokens that verify correctly.
os.environ.setdefault("JWT_SECRET", "test-shared-secret-for-ai-service")
TEST_SECRET = os.environ["JWT_SECRET"]

from fastapi.testclient import TestClient

from src.main import app

client = TestClient(app)


def _token(secret: str = TEST_SECRET, algorithm: str = "HS256", expired: bool = False) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": "doctor-123",
        "sub_type": "staff",
        "exp": now - timedelta(minutes=1) if expired else now + timedelta(minutes=15),
    }
    return jwt.encode(payload, secret, algorithm=algorithm)


@pytest.fixture(autouse=True)
def _reset_env(monkeypatch):
    # Every test starts outside production unless it opts in.
    monkeypatch.delenv("ENV", raising=False)
    yield


def test_dev_allows_missing_token():
    """Optional auth outside production: no Authorization header still works."""
    resp = client.post(
        "/v1/ai/interpret-report",
        json={"report_text": "cbc within normal limits", "report_type": "CBC"},
    )
    assert resp.status_code == 200


def test_dev_rejects_invalid_token_even_though_optional():
    """A *presented* token is always verified — garbage is always rejected,
    even in dev where no token at all would have been fine."""
    resp = client.post(
        "/v1/ai/interpret-report",
        json={"report_text": "x", "report_type": "CBC"},
        headers={"Authorization": "Bearer not-a-real-jwt"},
    )
    assert resp.status_code == 401


def test_dev_rejects_expired_token():
    resp = client.post(
        "/v1/ai/interpret-report",
        json={"report_text": "x", "report_type": "CBC"},
        headers={"Authorization": f"Bearer {_token(expired=True)}"},
    )
    assert resp.status_code == 401


def test_dev_accepts_valid_token():
    resp = client.post(
        "/v1/ai/interpret-report",
        json={"report_text": "x", "report_type": "CBC"},
        headers={"Authorization": f"Bearer {_token()}"},
    )
    assert resp.status_code == 200


def test_production_rejects_missing_token(monkeypatch):
    monkeypatch.setenv("ENV", "production")
    resp = client.post(
        "/v1/ai/interpret-report",
        json={"report_text": "x", "report_type": "CBC"},
    )
    assert resp.status_code == 401


def test_production_rejects_invalid_token(monkeypatch):
    monkeypatch.setenv("ENV", "production")
    resp = client.post(
        "/v1/ai/interpret-report",
        json={"report_text": "x", "report_type": "CBC"},
        headers={"Authorization": "Bearer garbage"},
    )
    assert resp.status_code == 401


def test_production_accepts_valid_token(monkeypatch):
    monkeypatch.setenv("ENV", "production")
    resp = client.post(
        "/v1/ai/interpret-report",
        json={"report_text": "x", "report_type": "CBC"},
        headers={"Authorization": f"Bearer {_token()}"},
    )
    assert resp.status_code == 200


def test_health_endpoint_never_requires_auth():
    """Liveness probe stays open regardless of environment."""
    resp = client.get("/health")
    assert resp.status_code == 200
