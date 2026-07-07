"""Migration up/down check for the appointment double-booking index.

Runs the real Alembic chain against a throwaway SQLite database (through the
project's async env.py) and asserts the partial unique index is created on
upgrade and removed on downgrade. Guards portability of the migration.
"""
import os
import sqlite3
import subprocess
import sys
from pathlib import Path

import pytest

PROJECT_ROOT = Path(__file__).resolve().parents[1]

MIGRATION_DB = PROJECT_ROOT / "test_appt_migration.db"
INDEX_NAME = "uq_appointment_active_slot"


def _index_exists() -> bool:
    conn = sqlite3.connect(MIGRATION_DB)
    try:
        rows = conn.execute(
            "SELECT name FROM sqlite_master WHERE type='index' AND name=?",
            (INDEX_NAME,),
        ).fetchall()
    finally:
        conn.close()
    return bool(rows)


def _alembic(*args: str) -> None:
    env = dict(os.environ, DATABASE_URL=f"sqlite+aiosqlite:///./{MIGRATION_DB.name}")
    subprocess.run(
        [sys.executable, "-m", "alembic", *args],
        cwd=str(PROJECT_ROOT),
        env=env,
        check=True,
        capture_output=True,
    )


@pytest.fixture(autouse=True)
def _cleanup():
    if MIGRATION_DB.exists():
        MIGRATION_DB.unlink()
    yield
    if MIGRATION_DB.exists():
        MIGRATION_DB.unlink()


def test_appointment_slot_index_migration_up_and_down():
    _alembic("upgrade", "head")
    assert _index_exists(), "partial unique index should exist after upgrade head"

    _alembic("downgrade", "-1")
    assert not _index_exists(), "index should be removed after downgrade"
