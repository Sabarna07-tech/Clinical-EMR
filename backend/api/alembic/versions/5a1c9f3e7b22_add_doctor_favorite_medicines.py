"""add doctor_favorite_medicines table (favorites quick-add)

Revision ID: 5a1c9f3e7b22
Revises: 4e5d7c8a9b10
"""
from alembic import op
import sqlalchemy as sa

revision = "5a1c9f3e7b22"
down_revision = "4e5d7c8a9b10"
branch_labels = None
depends_on = None

def upgrade() -> None:
    op.create_table(
        "doctor_favorite_medicines",
        sa.Column("id", sa.UUID(), primary_key=True),
        sa.Column("clinic_id", sa.UUID(), sa.ForeignKey("clinics.id"), nullable=False, index=True),
        sa.Column("doctor_id", sa.UUID(), sa.ForeignKey("clinic_staff.id"), nullable=False, index=True),
        sa.Column("medicine_name", sa.String(500), nullable=False),
        sa.Column("composition", sa.String(500), nullable=True),
        sa.Column("dosage", sa.String(120), nullable=True),
        sa.Column("frequency", sa.String(120), nullable=True),
        sa.Column("duration", sa.String(120), nullable=True),
        sa.Column("route", sa.String(50), nullable=True),
        sa.Column("timing", sa.String(50), nullable=True),
        sa.Column("quantity", sa.String(50), nullable=True),
        sa.Column("instructions", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.UniqueConstraint("doctor_id", "medicine_name", name="uq_doctor_favorite_medicine"),
    )

def downgrade() -> None:
    op.drop_table("doctor_favorite_medicines")
