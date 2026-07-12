"""Branded Rx PDF rendering (reportlab).

Chosen over enhancing the client's ``pdf_service.dart`` because the
``/{order_id}/download`` endpoint needs to hand back one canonical, signed
artifact regardless of which client (doctor app, patient app, pharmacy portal,
a browser) requests it — a server-rendered PDF is the single source of truth
for what "the Rx document" is, embeds the tamper-hash/QR server-side where the
signing state actually lives, and needs no per-client rendering code. The
existing client-side ``pdf_service.dart`` is untouched: it serves a different,
still-valid purpose (fully offline local print/share straight from on-device
SQLite data when there's no connectivity).
"""
from __future__ import annotations

from io import BytesIO
from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import (
    HRFlowable,
    Image,
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)

try:
    import qrcode
except ImportError:  # pragma: no cover — qrcode[pil] is a declared dependency
    qrcode = None


def _qr_flowable(url: str, size_mm: float = 25) -> Image | None:
    if qrcode is None:
        return None
    qr = qrcode.QRCode(border=1, box_size=6)
    qr.add_data(url)
    qr.make(fit=True)
    img = qr.make_image(fill_color="black", back_color="white")
    buf = BytesIO()
    img.save(buf, format="PNG")
    buf.seek(0)
    # Image() checks `hasattr(filename, "read")` to detect a file-like object —
    # pass the BytesIO directly rather than wrapping it in ImageReader (which
    # doesn't expose .read() and gets misdetected as a filename).
    return Image(buf, width=size_mm * mm, height=size_mm * mm)


def _logo_flowable(logo_url: str | None, max_mm: float = 20) -> Image | None:
    """Embeds a logo only when it's a *local* file path that exists.

    Never fetches a remote http(s) URL during PDF generation — that would add
    a blocking network call (and an SSRF surface) inside a request handler.
    Object-storage-backed logos can be supported later by pre-fetching them
    out of band; for now a remote logo_url is simply omitted from the PDF.
    """
    if not logo_url or logo_url.startswith(("http://", "https://")):
        return None
    path = Path(logo_url)
    if not path.is_file():
        return None
    try:
        return Image(str(path), width=max_mm * mm, height=max_mm * mm)
    except Exception:
        return None


def build_prescription_pdf(
    *,
    order,
    doctor_name: str,
    qualifications: str | None,
    specialization: str | None,
    registration_number: str | None,
    clinic_name: str,
    clinic_address: str | None,
    logo_url: str | None,
    patient_name: str,
    patient_phone: str | None,
    verify_url: str,
) -> bytes:
    """Render a branded Rx PDF for ``order`` (a PrescriptionOrder with its
    ``items`` relationship already eagerly loaded — this runs synchronously
    and must not touch the DB)."""
    buf = BytesIO()
    doc = SimpleDocTemplate(
        buf,
        pagesize=A4,
        topMargin=15 * mm,
        bottomMargin=15 * mm,
        leftMargin=18 * mm,
        rightMargin=18 * mm,
        title=f"Prescription {order.id}",
    )
    styles = getSampleStyleSheet()
    story = []

    clinic_block = [Paragraph(f"<b><font size=15>{clinic_name}</font></b>", styles["Normal"])]
    if clinic_address:
        clinic_block.append(Paragraph(clinic_address, styles["Normal"]))
    doctor_line = f"Dr. {doctor_name}"
    if qualifications:
        doctor_line += f", {qualifications}"
    clinic_block.append(Spacer(1, 2 * mm))
    clinic_block.append(Paragraph(f"<b>{doctor_line}</b>", styles["Normal"]))
    sub_line = " &nbsp;|&nbsp; ".join(
        part for part in [specialization, f"Reg. No: {registration_number}" if registration_number else None] if part
    )
    if sub_line:
        clinic_block.append(Paragraph(sub_line, styles["Normal"]))

    logo = _logo_flowable(logo_url)
    header_table = Table(
        [[logo, clinic_block]] if logo else [[clinic_block]],
        colWidths=[25 * mm, None] if logo else [None],
    )
    header_table.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP")]))
    story.append(header_table)
    story.append(Spacer(1, 3 * mm))
    story.append(HRFlowable(width="100%", thickness=1, color=colors.HexColor("#D1D5DB")))
    story.append(Spacer(1, 3 * mm))

    meta_line = f"<b>Patient:</b> {patient_name}"
    if patient_phone:
        meta_line += f" &nbsp;&nbsp; <b>Phone:</b> {patient_phone}"
    date_str = (order.signed_at or order.created_at).strftime("%d-%b-%Y %H:%M")
    meta_line += f" &nbsp;&nbsp; <b>Date:</b> {date_str}"
    story.append(Paragraph(meta_line, styles["Normal"]))
    story.append(Spacer(1, 4 * mm))

    story.append(Paragraph("Rx", ParagraphStyle("RxHeader", parent=styles["Heading2"])))
    story.append(Spacer(1, 1 * mm))

    table_data = [["Medicine", "Dosage", "Frequency", "Timing", "Route", "Duration", "Qty"]]
    for item in order.items:
        name_cell = item.medicine_name
        if item.composition:
            name_cell += f"<br/><font size=8 color='#6B7280'>{item.composition}</font>"
        table_data.append(
            [
                Paragraph(name_cell, styles["Normal"]),
                item.dosage or "-",
                item.frequency or "-",
                item.timing or "-",
                item.route or "-",
                item.duration or "-",
                item.quantity or "-",
            ]
        )
    item_table = Table(
        table_data,
        colWidths=[45 * mm, 20 * mm, 22 * mm, 22 * mm, 18 * mm, 22 * mm, 15 * mm],
        repeatRows=1,
    )
    item_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#2563EB")),
                ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                ("FONTSIZE", (0, 0), (-1, -1), 9),
                ("GRID", (0, 0), (-1, -1), 0.5, colors.HexColor("#E5E7EB")),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#F9FAFB")]),
            ]
        )
    )
    story.append(item_table)

    per_item_instructions = [i for i in order.items if i.instructions]
    if order.instructions or per_item_instructions:
        story.append(Spacer(1, 4 * mm))
        story.append(Paragraph("<b>Advice</b>", styles["Normal"]))
        if order.instructions:
            story.append(Paragraph(order.instructions, styles["Normal"]))
        for i in per_item_instructions:
            story.append(Paragraph(f"• {i.medicine_name}: {i.instructions}", styles["Normal"]))

    story.append(Spacer(1, 10 * mm))

    if order.status == "draft":
        sig_block = [
            Paragraph(
                "<b><font color='#B45309'>DRAFT &mdash; not signed, not valid for dispensing</font></b>",
                styles["Normal"],
            )
        ]
    else:
        signed_line = f"Digitally signed by Dr. {doctor_name}"
        if order.signed_at:
            signed_line += f" on {order.signed_at.strftime('%d-%b-%Y %H:%M')}"
        sig_block = [
            Paragraph(f"<b>{signed_line}</b>", styles["Normal"]),
            Paragraph(f"<font size=7 color='#6B7280'>Verification hash: {order.content_hash}</font>", styles["Normal"]),
            Paragraph(f"<font size=7 color='#6B7280'>Verify: {verify_url}</font>", styles["Normal"]),
        ]

    qr = _qr_flowable(verify_url)
    if qr:
        footer_table = Table([[sig_block, qr]], colWidths=[130 * mm, 30 * mm])
        footer_table.setStyle(
            TableStyle([("VALIGN", (0, 0), (-1, -1), "MIDDLE"), ("ALIGN", (1, 0), (1, 0), "RIGHT")])
        )
        story.append(footer_table)
    else:
        story.extend(sig_block)

    doc.build(story)
    return buf.getvalue()
