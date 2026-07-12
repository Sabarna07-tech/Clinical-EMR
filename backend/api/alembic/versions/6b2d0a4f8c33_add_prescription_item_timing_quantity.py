"""add timing and quantity columns to prescription_items (structured dosage)

Revision ID: 6b2d0a4f8c33
Revises: 5a1c9f3e7b22
"""
from alembic import op
import sqlalchemy as sa

revision = "6b2d0a4f8c33"
down_revision = "5a1c9f3e7b22"
branch_labels = None
depends_on = None

def upgrade() -> None:
    op.add_column("prescription_items", sa.Column("timing", sa.String(50), nullable=True))
    op.add_column("prescription_items", sa.Column("quantity", sa.String(50), nullable=True))

def downgrade() -> None:
    op.drop_column("prescription_items", "quantity")
    op.drop_column("prescription_items", "timing")
