"""Small, dependency-free FHIR R4 JSON bundle mapper for ABDM HIP sharing."""
from __future__ import annotations
from typing import Iterable

def _ref(resource: str, value: object) -> dict: return {"reference": f"{resource}/{value}"}
def build_bundle(*, patient, visits: Iterable = (), prescriptions: Iterable = (), reports: Iterable = (), vitals: Iterable = (), lab_orders: Iterable = ()) -> dict:
    entries = [{"resource": {"resourceType": "Patient", "id": str(patient.id), "identifier": ([{"system": "https://healthid.ndhm.gov.in", "value": patient.abha_id}] if patient.abha_id else []), "name": [{"text": patient.name}], "telecom": [{"system": "phone", "value": patient.phone}]}}]
    for visit in visits:
        entries.append({"resource": {"resourceType": "Composition", "id": str(visit.id), "status": "final", "type": {"text": "OPD consultation"}, "subject": _ref("Patient", patient.id), "date": str(visit.visit_date), "title": "OPD consultation", "section": [{"title": "Clinical note", "text": {"status": "generated", "div": f"<div>{visit.notes or visit.diagnosis or ''}</div>"}}]}})
    for order in prescriptions:
        for item in order.items:
            entries.append({"resource": {"resourceType": "MedicationRequest", "id": str(item.id), "status": "active", "intent": "order", "subject": _ref("Patient", patient.id), "medicationCodeableConcept": {"text": item.medicine_name}, "dosageInstruction": [{"text": " ".join(filter(None, [item.dosage, item.frequency, item.duration]))}]}})
    for report in reports:
        entries.append({"resource": {"resourceType": "DocumentReference", "id": str(report.id), "status": "current", "subject": _ref("Patient", patient.id), "description": report.title, "content": [{"attachment": {"contentType": report.mime_type or "application/octet-stream", "title": report.file_name or report.title}}]}})
    for vital in vitals:
        for code, value in (("systolic blood pressure", vital.systolic_bp), ("diastolic blood pressure", vital.diastolic_bp), ("blood glucose", vital.blood_glucose)):
            if value is not None: entries.append({"resource": {"resourceType": "Observation", "id": f"{vital.id}-{code[:3]}", "status": "final", "code": {"text": code}, "subject": _ref("Patient", patient.id), "valueQuantity": {"value": float(value)}}})
    for order in lab_orders:
        results = []
        for item in order.items:
            if item.result:
                obs_id = str(item.result.id); results.append(_ref("Observation", obs_id))
                entries.append({"resource": {"resourceType": "Observation", "id": obs_id, "status": "final", "code": {"text": item.test_name}, "subject": _ref("Patient", patient.id), "valueString": item.result.value, "interpretation": [{"text": item.result.flag}], "referenceRange": ([{"text": item.reference_range}] if item.reference_range else [])}})
        if results: entries.append({"resource": {"resourceType": "DiagnosticReport", "id": str(order.id), "status": "final", "code": {"text": "Laboratory report"}, "subject": _ref("Patient", patient.id), "result": results}})
    return {"resourceType": "Bundle", "type": "collection", "entry": entries}
