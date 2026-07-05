"""add_ambulance_service

Revision ID: a7c3e91f4d20
Revises: 1df882c4cbb0
Create Date: 2026-07-06

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision: str = 'a7c3e91f4d20'
down_revision: Union[str, Sequence[str], None] = '1df882c4cbb0'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'ambulances',
        sa.Column('id', sa.UUID(), primary_key=True),
        sa.Column('clinic_id', sa.UUID(), sa.ForeignKey('clinics.id'), nullable=False, index=True),
        sa.Column('branch_id', sa.UUID(), sa.ForeignKey('branches.id'), nullable=True, index=True),
        sa.Column('registration_number', sa.String(length=30), nullable=False),
        sa.Column('vehicle_type', sa.String(length=20), nullable=False),
        sa.Column('status', sa.String(length=30), nullable=False),
        sa.Column('driver_id', sa.UUID(), sa.ForeignKey('clinic_staff.id'), nullable=True),
        sa.Column('driver_name', sa.String(length=200), nullable=True),
        sa.Column('driver_phone', sa.String(length=20), nullable=True),
        sa.Column('current_lat', sa.Numeric(10, 7), nullable=True),
        sa.Column('current_lng', sa.Numeric(10, 7), nullable=True),
        sa.Column('last_location_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('capacity', sa.Integer(), nullable=False),
        sa.Column('equipment', sa.JSON(), nullable=False),
        sa.Column('base_fare', sa.Numeric(10, 2), nullable=False),
        sa.Column('per_km_rate', sa.Numeric(10, 2), nullable=False),
        sa.Column('is_active', sa.Boolean(), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.UniqueConstraint('clinic_id', 'registration_number', name='uq_ambulance_clinic_registration'),
    )

    op.create_table(
        'ambulance_requests',
        sa.Column('id', sa.UUID(), primary_key=True),
        sa.Column('clinic_id', sa.UUID(), sa.ForeignKey('clinics.id'), nullable=False, index=True),
        sa.Column('patient_id', sa.UUID(), sa.ForeignKey('patients.id'), nullable=True, index=True),
        sa.Column('requested_by_type', sa.String(length=20), nullable=False),
        sa.Column('requested_by_id', sa.UUID(), nullable=False),
        sa.Column('ambulance_id', sa.UUID(), sa.ForeignKey('ambulances.id'), nullable=True, index=True),
        sa.Column('vehicle_type', sa.String(length=20), nullable=False),
        sa.Column('request_type', sa.String(length=30), nullable=False),
        sa.Column('priority', sa.String(length=20), nullable=False),
        sa.Column('status', sa.String(length=40), nullable=False, index=True),
        sa.Column('pickup_address', sa.String(length=500), nullable=False),
        sa.Column('pickup_lat', sa.Numeric(10, 7), nullable=True),
        sa.Column('pickup_lng', sa.Numeric(10, 7), nullable=True),
        sa.Column('destination_facility_id', sa.UUID(), sa.ForeignKey('branches.id'), nullable=True),
        sa.Column('destination_address', sa.String(length=500), nullable=True),
        sa.Column('destination_lat', sa.Numeric(10, 7), nullable=True),
        sa.Column('destination_lng', sa.Numeric(10, 7), nullable=True),
        sa.Column('contact_phone', sa.String(length=20), nullable=False),
        sa.Column('chief_complaint', sa.Text(), nullable=True),
        sa.Column('notes', sa.Text(), nullable=True),
        sa.Column('scheduled_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('distance_km', sa.Numeric(10, 2), nullable=True),
        sa.Column('estimated_fare', sa.Numeric(10, 2), nullable=True),
        sa.Column('final_fare', sa.Numeric(10, 2), nullable=True),
        sa.Column('invoice_id', sa.UUID(), sa.ForeignKey('invoices.id'), nullable=True),
        sa.Column('cancellation_reason', sa.String(length=500), nullable=True),
        sa.Column('requested_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('assigned_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('dispatched_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('arrived_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('loaded_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('completed_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('cancelled_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    )

    op.create_table(
        'ambulance_location_pings',
        sa.Column('id', sa.UUID(), primary_key=True),
        sa.Column('request_id', sa.UUID(), sa.ForeignKey('ambulance_requests.id'), nullable=False, index=True),
        sa.Column('ambulance_id', sa.UUID(), sa.ForeignKey('ambulances.id'), nullable=False, index=True),
        sa.Column('lat', sa.Numeric(10, 7), nullable=False),
        sa.Column('lng', sa.Numeric(10, 7), nullable=False),
        sa.Column('recorded_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    )

    op.create_table(
        'ambulance_status_events',
        sa.Column('id', sa.UUID(), primary_key=True),
        sa.Column('request_id', sa.UUID(), sa.ForeignKey('ambulance_requests.id'), nullable=False, index=True),
        sa.Column('from_status', sa.String(length=40), nullable=False),
        sa.Column('to_status', sa.String(length=40), nullable=False),
        sa.Column('changed_by', sa.UUID(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    )


def downgrade() -> None:
    op.drop_table('ambulance_status_events')
    op.drop_table('ambulance_location_pings')
    op.drop_table('ambulance_requests')
    op.drop_table('ambulances')
