"""add ABDM patient attributes, consent artefact, and care contexts

Revision ID: 4e5d7c8a9b10
Revises: 0c4f8b2a1d7e
"""
from alembic import op
import sqlalchemy as sa

revision = "4e5d7c8a9b10"
down_revision = "0c4f8b2a1d7e"
branch_labels = None
depends_on = None

def upgrade() -> None:
    op.add_column("patients", sa.Column("abha_address", sa.String(100), nullable=True))
    op.create_unique_constraint("uq_patients_abha_address", "patients", ["abha_address"])
    op.add_column("consent_logs", sa.Column("artifact_ref", sa.String(200), nullable=True))
    op.create_table("abdm_care_contexts",
        sa.Column("id", sa.UUID(), primary_key=True),
        sa.Column("clinic_id", sa.UUID(), sa.ForeignKey("clinics.id"), nullable=False, index=True),
        sa.Column("patient_id", sa.UUID(), sa.ForeignKey("patients.id"), nullable=False, index=True),
        sa.Column("reference", sa.String(200), nullable=False, unique=True),
        sa.Column("gateway_link_ref", sa.String(200)),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")),
    )
def downgrade() -> None:
    op.drop_table("abdm_care_contexts")
    op.drop_column("consent_logs", "artifact_ref")
    op.drop_constraint("uq_patients_abha_address", "patients", type_="unique")
    op.drop_column("patients", "abha_address")
