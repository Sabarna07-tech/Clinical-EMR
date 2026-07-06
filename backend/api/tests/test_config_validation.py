"""Fail-fast production config validation (Phase 1).

Guards that ENV=production requires an explicit DATABASE_URL and CORS allowlist
so the app never silently falls back to the SQLite dev DB / dev CORS origins.
JWT_SECRET is enforced separately in security.py.
"""
import sys
from pathlib import Path

import pytest

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.main import validate_production_config  # noqa: E402


def test_production_requires_database_url_and_cors_origins():
    with pytest.raises(RuntimeError) as exc:
        validate_production_config({"ENV": "production", "JWT_SECRET": "x"})
    msg = str(exc.value)
    assert "DATABASE_URL" in msg
    assert "CORS_ORIGINS" in msg


def test_production_reports_only_the_missing_var():
    with pytest.raises(RuntimeError) as exc:
        validate_production_config(
            {"ENV": "production", "DATABASE_URL": "postgresql+asyncpg://u:p@h/db"}
        )
    msg = str(exc.value)
    assert "CORS_ORIGINS" in msg
    assert "DATABASE_URL" not in msg


def test_production_passes_when_all_required_set():
    # Should not raise.
    validate_production_config(
        {
            "ENV": "production",
            "DATABASE_URL": "postgresql+asyncpg://u:p@h/db",
            "CORS_ORIGINS": "https://app.example.com",
        }
    )


def test_development_config_is_not_enforced():
    # Dev defaults untouched: no ENV, or ENV != production, never raises.
    validate_production_config({})
    validate_production_config({"ENV": "development"})
