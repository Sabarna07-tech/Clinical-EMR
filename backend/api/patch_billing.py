import re

path = "e:/clinic_emr/backend/api/src/routers/billing.py"
with open(path, "r") as f:
    content = f.read()

# Add imports
if "verify_patient_access" not in content:
    content = content.replace("from ..schemas import InvoiceCreateSchema, InvoicePayRequest, InvoiceResponse", "from ..schemas import InvoiceCreateSchema, InvoicePayRequest, InvoiceResponse\nfrom ..security import get_current_user_token, verify_patient_access")

# Patch list_invoices
old_list = """def list_invoices(
    clinic_id: UUID = Query(...),
    patient_id: Optional[UUID] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
):
    \"\"\"List invoices with optional filters.\"\"\"
    query = db.query(InvoiceRecord).filter(InvoiceRecord.clinic_id == clinic_id)"""

new_list = """def list_invoices(
    clinic_id: UUID = Query(...),
    patient_id: Optional[UUID] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    skip: int = 0,
    limit: int = 50,
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    \"\"\"List invoices with optional filters.\"\"\"
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")
        clinic_id = token.get("clinic_id")
    verify_patient_access(token, patient_id or token.get("sub"), clinic_id)
    query = db.query(InvoiceRecord).filter(InvoiceRecord.clinic_id == clinic_id)"""

content = content.replace(old_list, new_list)

# Patch get_invoice
old_get = """def get_invoice(
    invoice_id: UUID,
    clinic_id: UUID = Query(...),
    db: Session = Depends(get_db),
):
    \"\"\"Get a single invoice with its line items.\"\"\"
    return _ensure_invoice_exists(db, invoice_id, clinic_id)"""

new_get = """def get_invoice(
    invoice_id: UUID,
    clinic_id: UUID = Query(...),
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    \"\"\"Get a single invoice with its line items.\"\"\"
    if token.get("sub_type") == "patient":
        clinic_id = token.get("clinic_id")
    invoice = _ensure_invoice_exists(db, invoice_id, clinic_id)
    verify_patient_access(token, invoice.patient_id, clinic_id)
    return invoice"""

content = content.replace(old_get, new_get)

with open(path, "w") as f:
    f.write(content)
print("billing.py patched")
