"""Runs the *entire* Alembic chain from an empty SQLite DB.

The rest of the suite builds its schema from ``Base.metadata.create_all()``
(model-level ``func.now()``), never from the migrations themselves, so
``alembic upgrade head`` — the actual deploy path (``release_command``) — was
never exercised end to end on SQLite. Several migrations used
``server_default=sa.text("now()")``, which is valid on Postgres but not on
SQLite (which needs ``CURRENT_TIMESTAMP``); this test guards against that
class of dialect-portability bug recurring.
"""
import os
import subprocess
import sys
from pathlib import Path

import pytest

PROJECT_ROOT = Path(__file__).resolve().parents[1]
MIGRATION_DB = PROJECT_ROOT / "test_full_chain_migration.db"


def _alembic(*args: str) -> subprocess.CompletedProcess:
    env = dict(os.environ, DATABASE_URL=f"sqlite+aiosqlite:///./{MIGRATION_DB.name}")
    return subprocess.run(
        [sys.executable, "-m", "alembic", *args],
        cwd=str(PROJECT_ROOT),
        env=env,
        capture_output=True,
        text=True,
    )


@pytest.fixture(autouse=True)
def _cleanup():
    if MIGRATION_DB.exists():
        MIGRATION_DB.unlink()
    yield
    if MIGRATION_DB.exists():
        MIGRATION_DB.unlink()


def test_alembic_upgrade_head_then_downgrade_base_on_fresh_sqlite():
    """The full chain must apply cleanly from nothing, and fully reverse."""
    upgrade = _alembic("upgrade", "head")
    assert upgrade.returncode == 0, (
        f"alembic upgrade head failed on SQLite:\n{upgrade.stdout}\n{upgrade.stderr}"
    )
    assert MIGRATION_DB.exists()

    downgrade = _alembic("downgrade", "base")
    assert downgrade.returncode == 0, (
        f"alembic downgrade base failed on SQLite:\n{downgrade.stdout}\n{downgrade.stderr}"
    )
