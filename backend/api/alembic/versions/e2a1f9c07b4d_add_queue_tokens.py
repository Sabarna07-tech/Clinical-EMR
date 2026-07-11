"""add queue_tokens table for OPD queue/token management

Revision ID: e2a1f9c07b4d
Revises: d5e0c7a3f8b1
Create Date: 2026-07-11

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision: str = 'e2a1f9c07b4d'
down_revision: Union[str, Sequence[str], None] = 'd5e0c7a3f8b1'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'queue_tokens',
        sa.Column('id', sa.UUID(), primary_key=True),
        sa.Column('clinic_id', sa.UUID(), sa.ForeignKey('clinics.id'), nullable=False, index=True),
        sa.Column('doctor_id', sa.UUID(), sa.ForeignKey('clinic_staff.id'), nullable=True, index=True),
        sa.Column('patient_id', sa.UUID(), sa.ForeignKey('patients.id'), nullable=True, index=True),
        sa.Column('patient_name', sa.String(length=200), nullable=True),
        sa.Column('appointment_id', sa.UUID(), sa.ForeignKey('appointments.id'), nullable=True),
        sa.Column('visit_id', sa.UUID(), sa.ForeignKey('visits.id'), nullable=True),
        sa.Column('service_date', sa.Date(), nullable=False, index=True),
        sa.Column('token_number', sa.Integer(), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False, index=True),
        sa.Column('priority', sa.String(length=20), nullable=False),
        sa.Column('notes', sa.String(length=500), nullable=True),
        sa.Column('issued_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('called_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('served_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
        sa.UniqueConstraint(
            'clinic_id', 'doctor_id', 'service_date', 'token_number',
            name='uq_queue_token_slot',
        ),
    )


def downgrade() -> None:
    op.drop_table('queue_tokens')
