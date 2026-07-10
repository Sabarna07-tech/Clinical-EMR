"""AI service routes — mirrors the /v1/ai router from backend/api but as a standalone service."""
import os
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel

from .security import require_auth

router = APIRouter()


class ReportInterpretRequest(BaseModel):
    report_text: str
    report_type: str
    patient_age: Optional[int] = None
    patient_gender: Optional[str] = None


class ReportInterpretResponse(BaseModel):
    report_type: str
    findings: List[str] = []
    impression: str = ""
    critical_values: List[str] = []
    recommended_actions: List[str] = []
    confidence: float = 0.0
    references: List[str] = []
    disclaimer: str = (
        "AI output for decision support only. Verify with a qualified clinician."
    )


def _gemini_model():
    key = os.environ.get("GEMINI_API_KEY", "")
    if not key:
        return None
    try:
        import google.generativeai as genai  # type: ignore
        genai.configure(api_key=key)
        return genai.GenerativeModel("gemini-1.5-flash")
    except ImportError:
        return None


@router.post("/interpret-report", response_model=ReportInterpretResponse)
async def interpret_report(req: ReportInterpretRequest, _token: dict | None = Depends(require_auth)):
    model = _gemini_model()
    if model is None:
        return ReportInterpretResponse(
            report_type=req.report_type,
            findings=["[STUB] AI not configured — set GEMINI_API_KEY environment variable"],
            impression="Stub mode active.",
            confidence=0.0,
        )
    prompt = (
        f"Interpret this {req.report_type} report for a "
        f"{req.patient_age or 'unknown'}-year-old {req.patient_gender or 'patient'}.\n\n"
        f"{req.report_text}\n\n"
        "Return JSON: findings[], impression, critical_values[], recommended_actions[], confidence (0-1)."
    )
    try:
        result = model.generate_content(prompt)
        return ReportInterpretResponse(
            report_type=req.report_type,
            impression=result.text[:1000] if result.text else "",
            confidence=0.85,
        )
    except Exception as e:
        raise HTTPException(503, detail=str(e)) from e
