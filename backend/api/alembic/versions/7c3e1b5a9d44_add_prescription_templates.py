"""add prescription_templates table (server-synced, doctor-customizable Rx templates)

Revision ID: 7c3e1b5a9d44
Revises: 6b2d0a4f8c33
"""
from alembic import op
import sqlalchemy as sa

revision = "7c3e1b5a9d44"
down_revision = "6b2d0a4f8c33"
branch_labels = None
depends_on = None

def upgrade() -> None:
    op.create_table(
        "prescription_templates",
        sa.Column("id", sa.UUID(), primary_key=True),
        sa.Column("clinic_id", sa.UUID(), sa.ForeignKey("clinics.id"), nullable=False, index=True),
        sa.Column("doctor_id", sa.UUID(), sa.ForeignKey("clinic_staff.id"), nullable=True, index=True),
        sa.Column("name", sa.String(200), nullable=False),
        sa.Column("condition", sa.String(200), nullable=True),
        sa.Column("items", sa.JSON(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )

def downgrade() -> None:
    op.drop_table("prescription_templates")
