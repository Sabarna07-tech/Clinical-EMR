"""CORS allowlist tests.

Guards the Phase 1 fix: the app must serve `Access-Control-Allow-Origin` only
for origins in the configured `CORS_ORIGINS` allowlist — never the previous
`allow_origins=["*"]` (which is both insecure and invalid together with
`allow_credentials=True`).
"""
import sys
from pathlib import Path

from fastapi.testclient import TestClient

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.main import app, cors_origins  # noqa: E402

client = TestClient(app)


def test_cors_allows_configured_origin():
    """An origin in the allowlist is echoed back with credentials enabled."""
    allowed = cors_origins[0]
    resp = client.get("/health", headers={"Origin": allowed})
    assert resp.status_code == 200
    assert resp.headers.get("access-control-allow-origin") == allowed
    assert resp.headers.get("access-control-allow-credentials") == "true"


def test_cors_rejects_unlisted_origin():
    """A disallowed origin receives no Access-Control-Allow-Origin header."""
    bogus = "http://malicious.example.com"
    assert bogus not in cors_origins
    resp = client.get("/health", headers={"Origin": bogus})
    assert resp.status_code == 200
    # No CORS header means the browser blocks the cross-origin read.
    assert "access-control-allow-origin" not in resp.headers


def test_cors_preflight_rejects_unlisted_origin():
    """A preflight from a disallowed origin is not granted CORS access."""
    bogus = "http://malicious.example.com"
    resp = client.options(
        "/v1/auth/login",
        headers={
            "Origin": bogus,
            "Access-Control-Request-Method": "POST",
        },
    )
    assert "access-control-allow-origin" not in resp.headers
