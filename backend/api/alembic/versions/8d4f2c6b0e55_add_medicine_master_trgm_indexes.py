"""add pg_trgm GIN indexes on medicine_master for fast ILIKE search (Postgres only)

Guarded to the postgresql dialect: SQLite (local dev / this migration's own
up/down test) has no pg_trgm extension and doesn't need it — ILIKE over 254k
rows is only a latency problem on the real Postgres deployment.

Revision ID: 8d4f2c6b0e55
Revises: 7c3e1b5a9d44
"""
from alembic import op

revision = "8d4f2c6b0e55"
down_revision = "7c3e1b5a9d44"
branch_labels = None
depends_on = None

def upgrade() -> None:
    if op.get_bind().dialect.name != "postgresql":
        return
    op.execute("CREATE EXTENSION IF NOT EXISTS pg_trgm")
    op.execute(
        "CREATE INDEX IF NOT EXISTS ix_medicine_master_name_trgm "
        "ON medicine_master USING gin (name gin_trgm_ops)"
    )
    op.execute(
        "CREATE INDEX IF NOT EXISTS ix_medicine_master_composition1_trgm "
        "ON medicine_master USING gin (short_composition1 gin_trgm_ops)"
    )
    op.execute(
        "CREATE INDEX IF NOT EXISTS ix_medicine_master_composition2_trgm "
        "ON medicine_master USING gin (short_composition2 gin_trgm_ops)"
    )

def downgrade() -> None:
    if op.get_bind().dialect.name != "postgresql":
        return
    op.execute("DROP INDEX IF EXISTS ix_medicine_master_composition2_trgm")
    op.execute("DROP INDEX IF EXISTS ix_medicine_master_composition1_trgm")
    op.execute("DROP INDEX IF EXISTS ix_medicine_master_name_trgm")
