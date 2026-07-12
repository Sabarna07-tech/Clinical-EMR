"""add clinics.logo_url (branded Rx letterhead)

Revision ID: 9e5a3d7c1f66
Revises: 8d4f2c6b0e55
"""
from alembic import op
import sqlalchemy as sa

revision = "9e5a3d7c1f66"
down_revision = "8d4f2c6b0e55"
branch_labels = None
depends_on = None

def upgrade() -> None:
    op.add_column("clinics", sa.Column("logo_url", sa.String(500), nullable=True))

def downgrade() -> None:
    op.drop_column("clinics", "logo_url")
