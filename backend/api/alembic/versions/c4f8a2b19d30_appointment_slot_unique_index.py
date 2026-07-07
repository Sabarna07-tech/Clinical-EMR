"""add partial unique index preventing appointment double-booking

Revision ID: c4f8a2b19d30
Revises: a7c3e91f4d20
Create Date: 2026-07-07

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision: str = 'c4f8a2b19d30'
down_revision: Union[str, Sequence[str], None] = 'a7c3e91f4d20'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # A doctor cannot hold two active appointments for the same date+time in a
    # clinic. Cancelled/rejected rows are excluded so freed slots are re-bookable.
    # Partial index WHERE is supported by both SQLite (>=3.8) and PostgreSQL.
    op.create_index(
        'uq_appointment_active_slot',
        'appointments',
        ['clinic_id', 'doctor_id', 'appointment_date', 'appointment_time'],
        unique=True,
        sqlite_where=sa.text("status NOT IN ('cancelled', 'rejected')"),
        postgresql_where=sa.text("status NOT IN ('cancelled', 'rejected')"),
    )


def downgrade() -> None:
    op.drop_index('uq_appointment_active_slot', table_name='appointments')
