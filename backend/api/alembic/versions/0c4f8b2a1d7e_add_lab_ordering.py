"""add lab catalog, orders, items, and results

Revision ID: 0c4f8b2a1d7e
Revises: f3b7d2a91c56
"""
from typing import Sequence, Union
from alembic import op
import sqlalchemy as sa

revision: str = "0c4f8b2a1d7e"
down_revision: Union[str, Sequence[str], None] = "f3b7d2a91c56"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table("lab_test_catalog",
        sa.Column("id", sa.UUID(), primary_key=True),
        sa.Column("clinic_id", sa.UUID(), sa.ForeignKey("clinics.id"), nullable=False, index=True),
        sa.Column("name", sa.String(300), nullable=False), sa.Column("loinc_code", sa.String(30)),
        sa.Column("specimen", sa.String(120)), sa.Column("price", sa.Numeric(12, 2), nullable=False, server_default="0"),
        sa.Column("reference_range", sa.String(200)), sa.Column("unit", sa.String(50)),
        sa.Column("service_catalog_id", sa.UUID(), sa.ForeignKey("service_catalog.id")),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")),
    )
    op.create_table("lab_orders",
        sa.Column("id", sa.UUID(), primary_key=True), sa.Column("clinic_id", sa.UUID(), sa.ForeignKey("clinics.id"), nullable=False, index=True),
        sa.Column("patient_id", sa.UUID(), sa.ForeignKey("patients.id"), nullable=False, index=True), sa.Column("visit_id", sa.UUID(), sa.ForeignKey("visits.id"), index=True),
        sa.Column("ordered_by", sa.UUID(), sa.ForeignKey("clinic_staff.id"), nullable=False), sa.Column("status", sa.String(30), nullable=False, server_default="ordered"),
        sa.Column("priority", sa.String(20), nullable=False, server_default="routine"), sa.Column("notes", sa.Text()),
        sa.Column("invoice_id", sa.UUID(), sa.ForeignKey("invoices.id")),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")), sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")),
    )
    op.create_index("ix_lab_orders_clinic_status", "lab_orders", ["clinic_id", "status"])
    op.create_table("lab_order_items",
        sa.Column("id", sa.UUID(), primary_key=True), sa.Column("order_id", sa.UUID(), sa.ForeignKey("lab_orders.id"), nullable=False, index=True),
        sa.Column("test_id", sa.UUID(), sa.ForeignKey("lab_test_catalog.id"), nullable=False), sa.Column("test_name", sa.String(300), nullable=False),
        sa.Column("price", sa.Numeric(12, 2), nullable=False, server_default="0"), sa.Column("reference_range", sa.String(200)), sa.Column("unit", sa.String(50)),
    )
    op.create_table("lab_results",
        sa.Column("id", sa.UUID(), primary_key=True), sa.Column("order_item_id", sa.UUID(), sa.ForeignKey("lab_order_items.id"), nullable=False, unique=True, index=True),
        sa.Column("value", sa.String(500)), sa.Column("unit", sa.String(50)), sa.Column("flag", sa.String(20), nullable=False, server_default="normal"),
        sa.Column("resulted_by", sa.UUID(), sa.ForeignKey("clinic_staff.id"), nullable=False), sa.Column("resulted_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.text("now()")),
        sa.Column("report_id", sa.UUID(), sa.ForeignKey("reports.id")),
    )


def downgrade() -> None:
    op.drop_table("lab_results")
    op.drop_table("lab_order_items")
    op.drop_index("ix_lab_orders_clinic_status", table_name="lab_orders")
    op.drop_table("lab_orders")
    op.drop_table("lab_test_catalog")
