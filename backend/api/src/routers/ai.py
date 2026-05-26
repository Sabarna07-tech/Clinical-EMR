from __future__ import annotations

import json
import os
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, status
from google import genai
from google.genai import types
from pydantic import BaseModel, ConfigDict
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import ClinicStaff, Patient, Visit, VitalSign
from ..security import get_current_staff_user

router = APIRouter()


class PatientContextRequest(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)

    patient_id: str


def _build_patient_context_string(
    patient: Patient,
    recent_vitals: list[VitalSign],
    recent_visits: list[Visit],
) -> str:
    vitals_section = []
    for vital in recent_vitals:
        vitals_section.append(
            {
                "recorded_at": vital.recorded_at.isoformat() if vital.recorded_at else None,
                "systolic_bp": vital.systolic_bp,
                "diastolic_bp": vital.diastolic_bp,
                "blood_glucose": float(vital.blood_glucose) if vital.blood_glucose is not None else None,
                "body_weight": float(vital.body_weight) if vital.body_weight is not None else None,
            }
        )

    visits_section = []
    for visit in recent_visits:
        visits_section.append(
            {
                "visit_date": visit.visit_date.isoformat() if visit.visit_date else None,
                "chief_complaint": visit.chief_complaint,
                "diagnosis": visit.diagnosis,
                "notes": visit.notes,
            }
        )

    context_payload = {
        "patient": {
            "id": str(patient.id),
            "name": patient.name,
            "phone": patient.phone,
            "dob": patient.dob.isoformat() if patient.dob else None,
            "blood_group": patient.blood_group,
        },
        "recent_vitals": vitals_section,
        "recent_visits": visits_section,
    }
    return json.dumps(context_payload, ensure_ascii=False, indent=2)


@router.post("/generate-summary")
def generate_summary(
    req: PatientContextRequest, 
    staff: ClinicStaff = Depends(get_current_staff_user),
    db: Session = Depends(get_db)
):
    try:
        patient_id = UUID(req.patient_id)
        clinic_id = staff.clinic_id
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid patient_id",
        ) from exc

    patient = (
        db.query(Patient)
        .filter(Patient.id == patient_id, Patient.clinic_id == clinic_id)
        .first()
    )
    if not patient:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Patient not found for clinic",
        )

    recent_vitals = (
        db.query(VitalSign)
        .filter(VitalSign.patient_id == patient_id, VitalSign.clinic_id == clinic_id)
        .order_by(VitalSign.recorded_at.desc())
        .limit(10)
        .all()
    )
    recent_visits = (
        db.query(Visit)
        .filter(Visit.patient_id == patient_id, Visit.clinic_id == clinic_id)
        .order_by(Visit.visit_date.desc())
        .limit(10)
        .all()
    )

    context_blob = _build_patient_context_string(patient, recent_vitals, recent_visits)
    api_key = os.environ.get("GEMINI_API_KEY")
    if not api_key:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="GEMINI_API_KEY is not configured",
        )

    client = genai.Client(api_key=api_key)

    prompt = (
        "You are an expert Clinical Assistant. Analyze the patient context below and return ONLY a valid JSON object.\n"
        "Required JSON schema:\n"
        "{\n"
        '  "clinical_summary": "string",\n'
        '  "abnormal_flags": ["string"],\n'
        '  "recommended_next_steps": ["string"]\n'
        "}\n"
        "Rules:\n"
        "- Use concise, clinically-relevant language.\n"
        "- Do not include markdown fences.\n"
        "- If data is insufficient, state uncertainty explicitly in clinical_summary and keep lists minimal.\n\n"
        f"Patient context:\n{context_blob}"
    )

    try:
        response = client.models.generate_content(
            model="gemini-2.5",
            contents=prompt,
            config=types.GenerateContentConfig(
                response_mime_type="application/json",
            ),
        )
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"AI service error: {exc}",
        ) from exc

    if not response.text:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Empty AI response",
        )

    try:
        return json.loads(response.text)
    except json.JSONDecodeError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="AI returned non-JSON response",
        ) from exc
