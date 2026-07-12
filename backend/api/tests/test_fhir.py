import sys
from pathlib import Path
from types import SimpleNamespace as NS

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.fhir import build_bundle

def test_bundle_contains_expected_r4_resources_and_references():
    patient = NS(id="patient", name="Asha", phone="999", abha_id="91-1")
    visit = NS(id="visit", visit_date="2026-01-01", notes="Review", diagnosis=None)
    prescription = NS(items=[NS(id="rx", medicine_name="Paracetamol", dosage="500 mg", frequency="OD", duration="3 days")])
    report = NS(id="doc", title="Scan", mime_type="application/pdf", file_name="scan.pdf")
    vital = NS(id="vital", systolic_bp=120, diastolic_bp=80, blood_glucose=None)
    result = NS(id="result", value="160", flag="high")
    lab = NS(id="lab", items=[NS(test_name="Hb", result=result, reference_range="70-100")])
    bundle = build_bundle(patient=patient, visits=[visit], prescriptions=[prescription], reports=[report], vitals=[vital], lab_orders=[lab])
    resources = [entry["resource"] for entry in bundle["entry"]]
    assert bundle["resourceType"] == "Bundle"
    assert {r["resourceType"] for r in resources} >= {"Patient", "Composition", "MedicationRequest", "DocumentReference", "Observation", "DiagnosticReport"}
    assert next(r for r in resources if r["resourceType"] == "Composition")["subject"]["reference"] == "Patient/patient"
