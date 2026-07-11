"""add pharmacy inventory/dispensing tables + GST fields on clinics/invoice_line_items

Revision ID: f3b7d2a91c56
Revises: e2a1f9c07b4d
Create Date: 2026-07-11

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision: str = 'f3b7d2a91c56'
down_revision: Union[str, Sequence[str], None] = 'e2a1f9c07b4d'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('clinics', sa.Column('state', sa.String(length=100), nullable=True))
    op.add_column('clinics', sa.Column('gstin', sa.String(length=15), nullable=True))

    op.add_column('invoice_line_items', sa.Column('hsn_code', sa.String(length=20), nullable=True))
    op.add_column('invoice_line_items', sa.Column('gst_rate', sa.Numeric(5, 2), nullable=False, server_default='0'))
    op.add_column('invoice_line_items', sa.Column('taxable_value', sa.Numeric(12, 2), nullable=False, server_default='0'))
    op.add_column('invoice_line_items', sa.Column('cgst_amount', sa.Numeric(12, 2), nullable=False, server_default='0'))
    op.add_column('invoice_line_items', sa.Column('sgst_amount', sa.Numeric(12, 2), nullable=False, server_default='0'))
    op.add_column('invoice_line_items', sa.Column('igst_amount', sa.Numeric(12, 2), nullable=False, server_default='0'))

    op.create_table(
        'pharmacy_items',
        sa.Column('id', sa.UUID(), primary_key=True),
        sa.Column('clinic_id', sa.UUID(), sa.ForeignKey('clinics.id'), nullable=False, index=True),
        sa.Column('medicine_master_id', sa.Integer(), sa.ForeignKey('medicine_master.id'), nullable=True),
        sa.Column('name', sa.String(length=500), nullable=False),
        sa.Column('hsn_code', sa.String(length=20), nullable=True),
        sa.Column('gst_rate', sa.Numeric(5, 2), nullable=False, server_default='0'),
        sa.Column('unit', sa.String(length=50), nullable=True),
        sa.Column('mrp', sa.Numeric(10, 2), nullable=True),
        sa.Column('sale_price', sa.Numeric(10, 2), nullable=False, server_default='0'),
        sa.Column('reorder_level', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('is_active', sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    )

    op.create_table(
        'stock_batches',
        sa.Column('id', sa.UUID(), primary_key=True),
        sa.Column('pharmacy_item_id', sa.UUID(), sa.ForeignKey('pharmacy_items.id'), nullable=False, index=True),
        sa.Column('batch_no', sa.String(length=100), nullable=False),
        sa.Column('expiry_date', sa.Date(), nullable=False, index=True),
        sa.Column('quantity', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('purchase_price', sa.Numeric(10, 2), nullable=True),
        sa.Column('received_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.UniqueConstraint('pharmacy_item_id', 'batch_no', name='uq_stock_batch_item_lot'),
    )

    op.create_table(
        'dispense_records',
        sa.Column('id', sa.UUID(), primary_key=True),
        sa.Column('clinic_id', sa.UUID(), sa.ForeignKey('clinics.id'), nullable=False, index=True),
        sa.Column('prescription_order_id', sa.UUID(), sa.ForeignKey('prescription_orders.id'), nullable=False, index=True),
        sa.Column('patient_id', sa.UUID(), sa.ForeignKey('patients.id'), nullable=False, index=True),
        sa.Column('dispensed_by', sa.UUID(), sa.ForeignKey('clinic_staff.id'), nullable=False),
        sa.Column('invoice_id', sa.UUID(), sa.ForeignKey('invoices.id'), nullable=True),
        sa.Column('dispensed_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('notes', sa.Text(), nullable=True),
    )

    op.create_table(
        'dispense_lines',
        sa.Column('id', sa.UUID(), primary_key=True),
        sa.Column('dispense_record_id', sa.UUID(), sa.ForeignKey('dispense_records.id'), nullable=False, index=True),
        sa.Column('pharmacy_item_id', sa.UUID(), sa.ForeignKey('pharmacy_items.id'), nullable=False),
        sa.Column('stock_batch_id', sa.UUID(), sa.ForeignKey('stock_batches.id'), nullable=False),
        sa.Column('quantity', sa.Integer(), nullable=False),
        sa.Column('unit_price', sa.Numeric(10, 2), nullable=False),
    )


def downgrade() -> None:
    op.drop_table('dispense_lines')
    op.drop_table('dispense_records')
    op.drop_table('stock_batches')
    op.drop_table('pharmacy_items')

    op.drop_column('invoice_line_items', 'igst_amount')
    op.drop_column('invoice_line_items', 'sgst_amount')
    op.drop_column('invoice_line_items', 'cgst_amount')
    op.drop_column('invoice_line_items', 'taxable_value')
    op.drop_column('invoice_line_items', 'gst_rate')
    op.drop_column('invoice_line_items', 'hsn_code')

    op.drop_column('clinics', 'gstin')
    op.drop_column('clinics', 'state')
