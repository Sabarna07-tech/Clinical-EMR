"""Engine-option + migration-URL config tests (Phase 3).

Pure/unit — no database connection. Proves:
* SQLite takes none of the Postgres pool/SSL/statement options (dev unchanged).
* Postgres direct gets a bounded pool; pooled (Supavisor) disables prepared
  statements in both asyncpg and the SQLAlchemy adapter and uses NullPool.
* SSL is applied for Postgres in production and never for SQLite.
* Migrations resolve the direct URL, falling back to DATABASE_URL.
"""
import sys
from pathlib import Path

from sqlalchemy.pool import NullPool

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.database import build_engine_options, resolve_migration_url, ssl_connect_args

SQLITE = "sqlite+aiosqlite:///./clinic_emr.db"
PG_DIRECT = "postgresql+asyncpg://u:p@db.example.com:5432/postgres"
PG_POOLER = "postgresql+asyncpg://u:p@aws-0-region.pooler.supabase.com:6543/postgres"


# ── SQLite: untouched ─────────────────────────────────────────────────────────

def test_sqlite_takes_no_postgres_options():
    assert build_engine_options(SQLITE, {}) == {}
    # Even in production, SQLite gets nothing (no SSL / pool / statement args).
    assert build_engine_options(SQLITE, {"ENV": "production"}) == {}


def test_sqlite_never_gets_ssl():
    assert ssl_connect_args(SQLITE, {"ENV": "production"}) == {}


# ── Postgres direct: bounded pool ─────────────────────────────────────────────

def test_postgres_direct_uses_bounded_pool():
    opts = build_engine_options(PG_DIRECT, {})
    assert opts["pool_size"] == 5
    assert opts["max_overflow"] == 10
    assert opts["pool_timeout"] == 30
    assert opts["pool_pre_ping"] is True
    assert opts["pool_recycle"] == 300
    assert opts.get("poolclass") is not NullPool
    # Direct connections support prepared statements — no cache tweaks.
    assert "statement_cache_size" not in opts.get("connect_args", {})


def test_postgres_direct_pool_env_overrides():
    opts = build_engine_options(
        PG_DIRECT,
        {"DB_POOL_SIZE": "20", "DB_MAX_OVERFLOW": "0", "DB_POOL_TIMEOUT": "5", "DB_POOL_RECYCLE": "60"},
    )
    assert opts["pool_size"] == 20
    assert opts["max_overflow"] == 0
    assert opts["pool_timeout"] == 5
    assert opts["pool_recycle"] == 60


# ── Postgres pooled (Supavisor): prepared statements disabled ─────────────────

def test_pooled_disables_prepared_statements():
    opts = build_engine_options(PG_DIRECT, {"DB_POOLED": "true"})
    assert opts["poolclass"] is NullPool
    ca = opts["connect_args"]
    assert ca["statement_cache_size"] == 0
    assert ca["prepared_statement_cache_size"] == 0
    # NullPool must not carry pool-sizing kwargs (incompatible).
    assert "pool_size" not in opts
    assert "max_overflow" not in opts


def test_pooler_autodetected_by_port_and_host():
    opts = build_engine_options(PG_POOLER, {})  # no DB_POOLED, detected by :6543/host
    assert opts["poolclass"] is NullPool
    assert opts["connect_args"]["statement_cache_size"] == 0
    assert opts["connect_args"]["prepared_statement_cache_size"] == 0


# ── SSL ───────────────────────────────────────────────────────────────────────

def test_ssl_applied_for_postgres_in_production():
    opts = build_engine_options(PG_DIRECT, {"ENV": "production"})
    assert "ssl" in opts["connect_args"]


def test_ssl_absent_for_postgres_in_dev_by_default():
    opts = build_engine_options(PG_DIRECT, {})
    assert "ssl" not in opts.get("connect_args", {})


def test_db_ssl_explicit_disable_and_enable():
    # Explicitly disabled even in prod → no ssl.
    assert ssl_connect_args(PG_DIRECT, {"ENV": "production", "DB_SSL": "disable"}) == {}
    # Explicitly enabled even in dev → ssl present.
    assert "ssl" in ssl_connect_args(PG_DIRECT, {"DB_SSL": "require"})


# ── Migration URL selection ───────────────────────────────────────────────────

def test_migration_url_prefers_direct_then_falls_back():
    # Explicit DIRECT_DATABASE_URL wins over the (pooled) DATABASE_URL.
    assert resolve_migration_url(
        {"DIRECT_DATABASE_URL": "postgresql://direct:5432/db", "DATABASE_URL": PG_POOLER}
    ) == "postgresql+asyncpg://direct:5432/db"
    # Falls back to DATABASE_URL when DIRECT is unset (dev unaffected).
    assert resolve_migration_url({"DATABASE_URL": "postgresql://h/db"}) == "postgresql+asyncpg://h/db"
    # Default SQLite when nothing is set.
    assert resolve_migration_url({}).startswith("sqlite+aiosqlite:///")
