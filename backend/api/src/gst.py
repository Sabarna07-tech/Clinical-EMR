"""GST tax-split helpers shared by billing.py (direct invoices) and
pharmacy.py (dispense-time invoices).

``unit_price`` throughout is treated as the pre-tax (taxable) price; GST is
computed on top of ``quantity * unit_price``, not backed out of an
inclusive price — the common convention for B2B/pharmacy GST invoicing in
India, as opposed to MRP-inclusive retail pricing.
"""
from __future__ import annotations

from uuid import UUID

from .models import InvoiceLineItem


def gst_split(
    taxable_value: float, gst_rate: float, clinic_state: str | None, patient_state: str | None
) -> tuple[float, float, float]:
    """Returns ``(cgst_amount, sgst_amount, igst_amount)`` for one line.

    Intra-state — same state, *or* either state unknown, since the common
    case here is a single/multi-branch Indian clinic serving local patients
    and an unset state shouldn't be misread as "definitely inter-state" —
    splits the rate evenly into CGST+SGST. A confirmed cross-state sale uses
    IGST instead.
    """
    # Numeric columns come back from SQLAlchemy as decimal.Decimal, which
    # can't mix with float in arithmetic — normalize both inputs up front.
    taxable_value = float(taxable_value)
    gst_rate = float(gst_rate)
    total_tax = taxable_value * (gst_rate / 100.0)
    is_inter_state = (
        clinic_state is not None
        and patient_state is not None
        and clinic_state.strip().lower() != patient_state.strip().lower()
    )
    if is_inter_state:
        return 0.0, 0.0, round(total_tax, 2)
    half = round(total_tax / 2.0, 2)
    return half, half, 0.0


def build_invoice_line(
    *,
    invoice_id: UUID,
    description: str,
    quantity: int,
    unit_price: float,
    hsn_code: str | None,
    gst_rate: float,
    clinic_state: str | None,
    patient_state: str | None,
) -> InvoiceLineItem:
    """Builds one ``InvoiceLineItem`` with its GST breakup computed and
    stored, so a later GST filing report reflects what was actually charged
    regardless of any subsequent change to the clinic's registered state."""
    taxable_value = round(quantity * unit_price, 2)
    cgst, sgst, igst = gst_split(taxable_value, gst_rate, clinic_state, patient_state)
    return InvoiceLineItem(
        invoice_id=invoice_id,
        description=description,
        quantity=quantity,
        unit_price=unit_price,
        hsn_code=hsn_code,
        gst_rate=gst_rate,
        taxable_value=taxable_value,
        cgst_amount=cgst,
        sgst_amount=sgst,
        igst_amount=igst,
    )


def line_total(line: InvoiceLineItem) -> float:
    """Taxable value + its GST — what this line actually adds to the invoice."""
    return (
        float(line.taxable_value)
        + float(line.cgst_amount)
        + float(line.sgst_amount)
        + float(line.igst_amount)
    )
