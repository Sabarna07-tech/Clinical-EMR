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

# A fully-configured real SMS provider — production requires one, so "complete
# config" cases include it to avoid the mock-in-production guard.
_REAL_SMS = {
    "SMS_PROVIDER": "msg91",
    "MSG91_AUTH_KEY": "k",
    "MSG91_SENDER_ID": "PULSED",
    "MSG91_TEMPLATE_ID": "t",
}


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
            **_REAL_SMS,
        }
    )


def test_development_config_is_not_enforced():
    # Dev defaults untouched: no ENV, or ENV != production, never raises.
    validate_production_config({})
    validate_production_config({"ENV": "development"})


def test_production_object_storage_requires_bucket_and_credentials():
    with pytest.raises(RuntimeError) as exc:
        validate_production_config(
            {
                "ENV": "production",
                "DATABASE_URL": "postgresql+asyncpg://u:p@h/db",
                "CORS_ORIGINS": "https://app.example.com",
                "STORAGE_BACKEND": "supabase",
                # STORAGE_BUCKET / SUPABASE_URL / SUPABASE_KEY intentionally missing
            }
        )
    msg = str(exc.value)
    assert "STORAGE_BUCKET" in msg
    assert "SUPABASE_URL" in msg
    assert "SUPABASE_KEY" in msg


def test_production_local_storage_needs_no_bucket():
    # STORAGE_BACKEND=local (the default) must not require object-storage vars.
    validate_production_config(
        {
            "ENV": "production",
            "DATABASE_URL": "postgresql+asyncpg://u:p@h/db",
            "CORS_ORIGINS": "https://app.example.com",
            "STORAGE_BACKEND": "local",
            **_REAL_SMS,
        }
    )


_PROD_BASE = {
    "ENV": "production",
    "DATABASE_URL": "postgresql+asyncpg://u:p@h/db",
    "CORS_ORIGINS": "https://app.example.com",
}


def test_production_rejects_mock_sms_provider():
    # A prod build must configure a real provider — the mock only logs.
    with pytest.raises(RuntimeError) as exc:
        validate_production_config({**_PROD_BASE})  # SMS_PROVIDER unset -> mock
    assert "SMS_PROVIDER" in str(exc.value)


def test_production_msg91_requires_its_keys():
    with pytest.raises(RuntimeError) as exc:
        validate_production_config({**_PROD_BASE, "SMS_PROVIDER": "msg91"})
    msg = str(exc.value)
    assert "MSG91_AUTH_KEY" in msg
    assert "MSG91_SENDER_ID" in msg
    assert "MSG91_TEMPLATE_ID" in msg


def test_production_msg91_passes_with_keys():
    validate_production_config({**_PROD_BASE, **_REAL_SMS})  # should not raise


def test_production_rejects_unknown_sms_provider():
    with pytest.raises(RuntimeError) as exc:
        validate_production_config({**_PROD_BASE, "SMS_PROVIDER": "carrier-pigeon"})
    assert "SMS_PROVIDER" in str(exc.value)


def test_production_rejects_postgres_with_ssl_disabled():
    with pytest.raises(RuntimeError) as exc:
        validate_production_config(
            {
                **_PROD_BASE,
                "DATABASE_URL": "postgresql://u:p@h:5432/db",
                "DB_SSL": "disable",
                **_REAL_SMS,
            }
        )
    assert "DB_SSL" in str(exc.value)


def test_production_postgres_ssl_default_is_fine():
    # DB_SSL unset in prod → SSL defaults on → no complaint.
    validate_production_config(
        {**_PROD_BASE, "DATABASE_URL": "postgresql://u:p@h:5432/db", **_REAL_SMS}
    )


# ── WhatsApp: opt-in, so disabled (the default) requires nothing ────────────

def test_production_whatsapp_disabled_by_default_requires_nothing():
    # WHATSAPP_ENABLED unset → no WhatsApp config required at all.
    validate_production_config({**_PROD_BASE, **_REAL_SMS})


def test_production_whatsapp_enabled_rejects_mock_provider():
    with pytest.raises(RuntimeError) as exc:
        validate_production_config(
            {**_PROD_BASE, **_REAL_SMS, "WHATSAPP_ENABLED": "true"}
        )  # WHATSAPP_PROVIDER unset -> mock
    assert "WHATSAPP_PROVIDER" in str(exc.value)


def test_production_whatsapp_cloud_requires_its_credentials():
    with pytest.raises(RuntimeError) as exc:
        validate_production_config(
            {
                **_PROD_BASE, **_REAL_SMS,
                "WHATSAPP_ENABLED": "true",
                "WHATSAPP_PROVIDER": "cloud",
            }
        )
    msg = str(exc.value)
    assert "WHATSAPP_TOKEN" in msg
    assert "WHATSAPP_PHONE_ID" in msg


def test_production_whatsapp_cloud_passes_with_credentials():
    validate_production_config(
        {
            **_PROD_BASE, **_REAL_SMS,
            "WHATSAPP_ENABLED": "true",
            "WHATSAPP_PROVIDER": "cloud",
            "WHATSAPP_TOKEN": "t",
            "WHATSAPP_PHONE_ID": "p",
        }
    )


def test_production_whatsapp_rejects_unknown_provider():
    with pytest.raises(RuntimeError) as exc:
        validate_production_config(
            {
                **_PROD_BASE, **_REAL_SMS,
                "WHATSAPP_ENABLED": "true",
                "WHATSAPP_PROVIDER": "carrier-pigeon",
            }
        )
    assert "WHATSAPP_PROVIDER" in str(exc.value)
