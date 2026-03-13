"""
AI proxy router.

All AI calls from the mobile app should route through this endpoint so that
no model API keys are embedded in the mobile binary.

The actual model key (GEMINI_API_KEY / OPENAI_API_KEY) is read from
environment variables at runtime, never stored in source code.

Local development:
    export GEMINI_API_KEY=your-key-here
    uvicorn src.main:app --reload
"""
import os
from typing import List, Optional
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel

router = APIRouter()

# ── AI client factory (loaded lazily so the import doesn't break if not installed) ──

def _get_gemini_model():
    """Return a configured Gemini model, or None if SDK not available / key missing."""
    api_key = os.environ.get("GEMINI_API_KEY", "")
    if not api_key:
        return None
    try:
        import google.generativeai as genai  # type: ignore
        genai.configure(api_key=api_key)
        return genai.GenerativeModel("gemini-1.5-flash")
    except ImportError:
        return None


# ── Request / Response models ─────────────────────────────────────────────────

class AiReportInterpretRequest(BaseModel):
    report_text: str
    report_type: str
    patient_age: Optional[int] = None
    patient_gender: Optional[str] = None


class AiReportInterpretResponse(BaseModel):
    report_type: str
    findings: List[str] = []
    impression: str = ""
    critical_values: List[str] = []
    recommended_actions: List[str] = []
    confidence: float = 0.0
    references: List[str] = []
    disclaimer: str = (
        "This AI output is for clinical decision support only. "
        "Always verify with a qualified medical professional."
    )


class PrescriptionAssistRequest(BaseModel):
    diagnosis: str
    patient_age: int
    patient_weight: float
    allergies: Optional[str] = None
    existing_medications: List[str] = []


class SummarizeNotesRequest(BaseModel):
    notes: str
    language: str = "en"


# ── Endpoints ─────────────────────────────────────────────────────────────────

@router.post("/interpret-report", response_model=AiReportInterpretResponse)
async def interpret_report(req: AiReportInterpretRequest):
    """
    AI interpretation of a lab/radiology report.
    Uses Gemini if configured; returns a stub response otherwise (for local dev).
    """
    model = _get_gemini_model()
    if model is None:
        # Stub response for local development without a key
        return AiReportInterpretResponse(
            report_type=req.report_type,
            findings=["[STUB] Report received — AI model not configured."],
            impression="Stub interpretation. Set GEMINI_API_KEY to enable.",
            confidence=0.0,
        )

    prompt = (
        f"You are a clinical assistant. Interpret the following {req.report_type} report "
        f"for a patient aged {req.patient_age or 'unknown'}, gender {req.patient_gender or 'unknown'}.\n\n"
        f"Report:\n{req.report_text}\n\n"
        "Return a JSON object with keys: findings (list), impression (str), "
        "critical_values (list), recommended_actions (list), confidence (float 0-1)."
    )
    try:
        response = model.generate_content(prompt)
        # TODO: parse structured JSON from response.text
        return AiReportInterpretResponse(
            report_type=req.report_type,
            impression=response.text[:500] if response.text else "",
            confidence=0.8,
        )
    except Exception as exc:
        raise HTTPException(status_code=503, detail=f"AI service error: {exc}") from exc


@router.post("/prescription-assist")
async def prescription_assist(req: PrescriptionAssistRequest):
    """AI-assisted prescription suggestion based on diagnosis."""
    model = _get_gemini_model()
    if model is None:
        return {
            "suggestions": [],
            "warnings": ["AI model not configured — set GEMINI_API_KEY"],
            "disclaimer": "Stub response.",
        }
    prompt = (
        f"Suggest medications for diagnosis: {req.diagnosis}. "
        f"Patient: age {req.patient_age}, weight {req.patient_weight}kg. "
        f"Allergies: {req.allergies or 'none'}. "
        f"Current meds: {', '.join(req.existing_medications) or 'none'}."
    )
    try:
        response = model.generate_content(prompt)
        return {
            "suggestions": [],
            "warnings": [],
            "raw": response.text,
            "disclaimer": "AI output — verify with clinical guidelines.",
        }
    except Exception as exc:
        raise HTTPException(status_code=503, detail=f"AI service error: {exc}") from exc


@router.post("/summarize-notes")
async def summarize_notes(req: SummarizeNotesRequest):
    """AI summarization of clinical notes."""
    model = _get_gemini_model()
    if model is None:
        return {"summary": "AI not configured.", "key_points": [], "follow_up_flags": []}
    prompt = (
        f"Summarize the following clinical notes concisely in {req.language}. "
        "Return JSON with keys: summary, key_points (list), follow_up_flags (list).\n\n"
        f"Notes:\n{req.notes}"
    )
    try:
        response = model.generate_content(prompt)
        return {"summary": response.text, "key_points": [], "follow_up_flags": []}
    except Exception as exc:
        raise HTTPException(status_code=503, detail=f"AI service error: {exc}") from exc
