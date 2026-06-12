from __future__ import annotations

import json
import os
from uuid import UUID

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile, status
from google import genai
from google.genai import types
from pydantic import BaseModel, ConfigDict
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import ClinicStaff, Patient, Visit, VitalSign
from ..security import get_current_staff_user
from sqlalchemy import select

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
async def generate_summary(
    req: PatientContextRequest, 
    staff: ClinicStaff = Depends(get_current_staff_user),
    db: AsyncSession = Depends(get_db)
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
        (await db.execute(select(Patient)
        .filter(Patient.id == patient_id, Patient.clinic_id == clinic_id))).scalars().first()
    )
    if not patient:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Patient not found for clinic",
        )

    recent_vitals = (
        (await db.execute(select(VitalSign)
        .filter(VitalSign.patient_id == patient_id, VitalSign.clinic_id == clinic_id)
        .order_by(VitalSign.recorded_at.desc())
        .limit(10))).scalars().all()
    )
    recent_visits = (
        (await db.execute(select(Visit)
        .filter(Visit.patient_id == patient_id, Visit.clinic_id == clinic_id)
        .order_by(Visit.visit_date.desc())
        .limit(10))).scalars().all()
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


SCRIBE_PROMPT = """You are an ambient clinical scribe. The audio is a recorded doctor-patient consultation (possibly in English, Hindi, Bengali, or a mix). Transcribe it, then produce a structured SOAP-style clinical note as ONLY a valid JSON object with this exact schema:
{
  "transcript": "string",
  "chief_complaint": "string",
  "history_of_present_illness": "string",
  "examination_findings": "string",
  "diagnosis": "string",
  "investigations": ["string"],
  "advice": ["string"],
  "follow_up": "string",
  "prescriptions": [
    {
      "medicine_name": "string",
      "dosage": "string",
      "frequency": "string",
      "duration": "string",
      "instructions": "string"
    }
  ]
}
Rules:
- Use concise clinical language in English regardless of the spoken language.
- Leave fields as empty strings/arrays when not mentioned; never invent findings.
- Do not include markdown fences."""


@router.post("/scribe")
async def scribe_encounter(
    file: UploadFile = File(...),
    staff: ClinicStaff = Depends(get_current_staff_user),
):
    """Ambient clinical scribing: accepts a consultation audio recording and
    returns a structured SOAP note generated by Gemini's multimodal model."""
    api_key = os.environ.get("GEMINI_API_KEY")
    if not api_key:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="GEMINI_API_KEY is not configured",
        )

    audio_bytes = await file.read()
    if not audio_bytes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Empty audio upload",
        )
    if len(audio_bytes) > 25 * 1024 * 1024:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail="Audio file exceeds the 25 MB limit",
        )

    mime_type = file.content_type or "audio/aac"

    client = genai.Client(api_key=api_key)
    try:
        response = client.models.generate_content(
            model="gemini-2.0-flash",
            contents=[
                types.Part.from_bytes(data=audio_bytes, mime_type=mime_type),
                SCRIBE_PROMPT,
            ],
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
