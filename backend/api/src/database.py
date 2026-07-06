"""Database engine, session factory, and dependency injection (async).

The async engine is configured from the environment via ``build_engine_options``
(a pure, unit-testable helper) so the same code runs on local SQLite, a direct
Postgres connection, or Supabase's transaction pooler:

* **SQLite** (dev default) — no pool/SSL/statement options; effortless, unchanged.
* **Postgres direct (5432)** — bounded, pre-pinged, recycled SQLAlchemy pool.
* **Postgres pooled (Supavisor, 6543)** — prepared statements disabled in both
  asyncpg (``statement_cache_size=0``) and the SQLAlchemy adapter
  (``prepared_statement_cache_size=0``), with ``NullPool`` so Supavisor owns
  pooling. This avoids the ``prepared statement "__asyncpg_..." does not exist``
  failures that transaction pooling causes.

Migrations use a **direct** connection (``DIRECT_DATABASE_URL``), never the
pooler — see ``alembic/env.py``.
"""
from __future__ import annotations

import os
import ssl as ssl_lib
from collections.abc import Mapping
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase
from sqlalchemy.pool import NullPool

load_dotenv(dotenv_path=Path(__file__).resolve().parents[1] / ".env")

_DEFAULT_SQLITE_URL = "sqlite+aiosqlite:///./clinic_emr.db"


def coerce_async_url(url: str) -> str:
    """Coerce sync driver URLs to their async equivalents (unchanged behavior)."""
    if url.startswith("postgresql://"):
        return url.replace("postgresql://", "postgresql+asyncpg://", 1)
    if url.startswith("postgres://"):
        return url.replace("postgres://", "postgresql+asyncpg://", 1)
    if url.startswith("sqlite:///"):
        return url.replace("sqlite:///", "sqlite+aiosqlite:///", 1)
    return url


def _is_sqlite(url: str) -> bool:
    return url.startswith("sqlite")


def _truthy(value: str | None) -> bool:
    return (value or "").strip().lower() in ("1", "true", "yes", "on", "require", "required")


def ssl_disabled(value: str | None) -> bool:
    """True when a DB_SSL value explicitly turns SSL off."""
    return (value or "").strip().lower() in ("0", "false", "no", "off", "disable", "disabled")


def _is_pooled(url: str, env: Mapping[str, str]) -> bool:
    """Whether to treat the connection as the Supabase transaction pooler."""
    if _truthy(env.get("DB_POOLED")):
        return True
    # Supavisor listens on 6543; its hosts contain 'pooler.supabase.com'.
    return ":6543" in url or "pooler.supabase.com" in url


def _ssl_enabled(env: Mapping[str, str]) -> bool:
    db_ssl = env.get("DB_SSL")
    if db_ssl is not None:
        return not ssl_disabled(db_ssl)
    # Default: require SSL in production, off elsewhere.
    return env.get("ENV") == "production"


def ssl_connect_args(database_url: str, env: Mapping[str, str]) -> dict:
    """asyncpg SSL connect args for a Postgres URL (empty for SQLite / SSL off)."""
    if _is_sqlite(database_url):
        return {}
    if _ssl_enabled(env):
        return {"ssl": ssl_lib.create_default_context()}
    return {}


def build_engine_options(database_url: str, env: Mapping[str, str]) -> dict:
    """Return ``create_async_engine`` kwargs for a URL + environment.

    Pure and unit-testable — makes no connection. SQLite gets nothing extra so
    local dev is untouched; Postgres gets SSL plus either the Supavisor-safe
    pooled config or a bounded direct pool.
    """
    if _is_sqlite(database_url):
        return {}  # SQLite: none of the Postgres pool/SSL/statement options.

    opts: dict = {}
    connect_args: dict = dict(ssl_connect_args(database_url, env))

    if _is_pooled(database_url, env):
        # Supabase Supavisor (transaction pooler, 6543) does not support prepared
        # statements — disable them in asyncpg AND the SQLAlchemy asyncpg adapter,
        # and let Supavisor own connection pooling.
        opts["poolclass"] = NullPool
        connect_args["statement_cache_size"] = 0
        connect_args["prepared_statement_cache_size"] = 0
    else:
        # Direct Postgres: a bounded, pre-pinged, recycled pool.
        opts["pool_size"] = int(env.get("DB_POOL_SIZE", "5"))
        opts["max_overflow"] = int(env.get("DB_MAX_OVERFLOW", "10"))
        opts["pool_timeout"] = int(env.get("DB_POOL_TIMEOUT", "30"))
        opts["pool_pre_ping"] = True
        opts["pool_recycle"] = int(env.get("DB_POOL_RECYCLE", "300"))

    if connect_args:
        opts["connect_args"] = connect_args
    return opts


def resolve_migration_url(env: Mapping[str, str]) -> str:
    """Direct (non-pooled) URL for migrations; falls back to DATABASE_URL."""
    raw = env.get("DIRECT_DATABASE_URL") or env.get("DATABASE_URL", _DEFAULT_SQLITE_URL)
    return coerce_async_url(raw)


DATABASE_URL = coerce_async_url(os.getenv("DATABASE_URL", _DEFAULT_SQLITE_URL))
# DDL must run over a direct connection (Supabase 5432), never the pooler.
DIRECT_DATABASE_URL = resolve_migration_url(os.environ)

engine = create_async_engine(DATABASE_URL, **build_engine_options(DATABASE_URL, os.environ))

SessionLocal = async_sessionmaker(
    autocommit=False,
    autoflush=False,
    bind=engine,
    class_=AsyncSession,
    expire_on_commit=False,
)


class Base(DeclarativeBase):
    """Shared declarative base; all SQLAlchemy models inherit from this."""


async def get_db():
    """FastAPI dependency: yields an async DB session and always closes it."""
    async with SessionLocal() as db:
        yield db
