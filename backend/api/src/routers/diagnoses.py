"""ICD-10 Diagnosis Router for Clinical Safety features."""
from __future__ import annotations

from fastapi import APIRouter, Depends

from ..schemas import ICD10CodeResponse
from ..security import get_current_user_token

router = APIRouter()

# A curated mock list of common ICD-10 codes for the demo
COMMON_ICD10_CODES = [
    {"code": "J01.90", "description": "Acute sinusitis, unspecified"},
    {"code": "J02.9", "description": "Acute pharyngitis, unspecified"},
    {"code": "J06.9", "description": "Acute upper respiratory infection, unspecified"},
    {"code": "I10", "description": "Essential (primary) hypertension"},
    {"code": "E11.9", "description": "Type 2 diabetes mellitus without complications"},
    {"code": "J45.909", "description": "Unspecified asthma, uncomplicated"},
    {"code": "L20.9", "description": "Atopic dermatitis, unspecified"},
    {"code": "M54.50", "description": "Low back pain, unspecified"},
    {"code": "R51.9", "description": "Headache, unspecified"},
    {"code": "K21.9", "description": "Gastro-esophageal reflux disease without esophagitis"},
    {"code": "E78.5", "description": "Hyperlipidemia, unspecified"},
    {"code": "F41.1", "description": "Generalized anxiety disorder"},
    {"code": "F32.A", "description": "Depression, unspecified"},
    {"code": "N39.0", "description": "Urinary tract infection, site not specified"},
    {"code": "A09", "description": "Infectious gastroenteritis and colitis, unspecified"},
    {"code": "B35.3", "description": "Tinea pedis"},
    {"code": "J44.9", "description": "Chronic obstructive pulmonary disease, unspecified"},
    {"code": "M19.90", "description": "Unspecified osteoarthritis, unspecified site"},
    {"code": "E03.9", "description": "Hypothyroidism, unspecified"},
    {"code": "H10.9", "description": "Unspecified conjunctivitis"},
]

@router.get("/search", response_model=list[ICD10CodeResponse])
def search_diagnoses(
    q: str = "",
    token: dict = Depends(get_current_user_token),
):
    """Search for ICD-10 diagnosis codes.
    
    If 'q' is empty, returns common codes. Otherwise, matches by code or description.
    """
    if not q:
        return COMMON_ICD10_CODES[:10]
        
    query = q.lower()
    results = [
        code for code in COMMON_ICD10_CODES
        if query in code["code"].lower() or query in code["description"].lower()
    ]
    return results
