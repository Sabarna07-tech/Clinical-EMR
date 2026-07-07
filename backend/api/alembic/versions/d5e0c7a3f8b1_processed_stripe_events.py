"""add processed_stripe_events table for webhook idempotency

Revision ID: d5e0c7a3f8b1
Revises: c4f8a2b19d30
Create Date: 2026-07-07

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision: str = 'd5e0c7a3f8b1'
down_revision: Union[str, Sequence[str], None] = 'c4f8a2b19d30'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # Idempotency ledger: one row per Stripe event id ever processed. The unique
    # primary key makes redelivered events (and concurrent duplicates) safe.
    op.create_table(
        'processed_stripe_events',
        sa.Column('event_id', sa.String(length=255), primary_key=True),
        sa.Column('type', sa.String(length=100), nullable=False),
        sa.Column('received_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    )


def downgrade() -> None:
    op.drop_table('processed_stripe_events')
