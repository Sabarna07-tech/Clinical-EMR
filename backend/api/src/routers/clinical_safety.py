"""Clinical Safety router — allergy checks, drug-drug interactions, contraindications.

Provides endpoints to:
- Manage patient allergies
- Check proposed prescriptions against patient allergies
- Check drug-drug interactions for a list of medicines
"""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..audit import log_audit
from ..database import get_db
from ..drug_interactions import check_allergy_conflicts, check_drug_drug_interactions
from ..models import ClinicStaff, Patient, PatientAllergy
from ..permissions import require_permission
from ..security import get_current_user_token, verify_patient_access
from ..schemas import (
    DrugInteractionCheckRequest,
    InteractionWarningSchema,
    PatientAllergyCreate,
    PatientAllergyResponse,
    SafetyCheckRequest,
    SafetyCheckResponse,
)

router = APIRouter()


# ── Patient allergies ───────────────────────────────────────────────────────


@router.get(
    "/patient/{patient_id}/allergies",
    response_model=list[PatientAllergyResponse],
)
def get_patient_allergies(
    patient_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    db: Session = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    """Get all known allergies for a patient."""
    actual_clinic_id = token.get("clinic_id")
    verify_patient_access(token, patient_id, actual_clinic_id)
    if not db.query(Patient).filter(Patient.id == patient_id, Patient.clinic_id == actual_clinic_id).first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    allergies = (
        db.query(PatientAllergy)
        .filter(PatientAllergy.patient_id == patient_id, PatientAllergy.clinic_id == actual_clinic_id)
        .order_by(PatientAllergy.recorded_at.desc())
        .all()
    )
    return allergies


@router.post(
    "/patient/{patient_id}/allergies",
    response_model=PatientAllergyResponse,
    status_code=status.HTTP_201_CREATED,
)
def add_patient_allergy(
    patient_id: UUID,
    payload: PatientAllergyCreate,
    current_user: ClinicStaff = Depends(require_permission("can_record_vitals")),
    db: Session = Depends(get_db),
):
    """Add an allergy record to a patient."""
    actual_clinic_id = current_user.clinic_id
    payload.clinic_id = actual_clinic_id
    if not db.query(Patient).filter(Patient.id == patient_id, Patient.clinic_id == actual_clinic_id).first():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    valid_severities = {"mild", "moderate", "severe", "unknown"}
    if payload.severity not in valid_severities:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid severity. Must be one of: {', '.join(sorted(valid_severities))}",
        )

    allergy = PatientAllergy(
        patient_id=patient_id,
        clinic_id=payload.clinic_id,
        allergen=payload.allergen.strip(),
        reaction=payload.reaction,
        severity=payload.severity,
        recorded_by=current_user.id,
    )
    db.add(allergy)

    try:
        log_audit(
            db,
            staff_id=current_user.id,
            clinic_id=payload.clinic_id,
            action="add_patient_allergy",
            entity_type="patient_allergy",
            entity_id=allergy.id,
            details={"patient_id": str(patient_id), "allergen": payload.allergen},
        )
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"This allergy is already recorded for this patient: {exc}",
        ) from exc

    db.refresh(allergy)
    return allergy


@router.delete(
    "/patient/{patient_id}/allergies/{allergy_id}",
    status_code=status.HTTP_204_NO_CONTENT,
)
def remove_patient_allergy(
    patient_id: UUID,
    allergy_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    current_user: ClinicStaff = Depends(require_permission("can_record_vitals")),
    db: Session = Depends(get_db),
):
    """Remove an allergy record from a patient."""
    actual_clinic_id = current_user.clinic_id
    allergy = (
        db.query(PatientAllergy)
        .filter(
            PatientAllergy.id == allergy_id,
            PatientAllergy.patient_id == patient_id,
            PatientAllergy.clinic_id == actual_clinic_id,
        )
        .first()
    )
    if not allergy:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Allergy record not found")

    log_audit(
        db,
        staff_id=current_user.id,
        clinic_id=actual_clinic_id,
        action="remove_patient_allergy",
        entity_type="patient_allergy",
        entity_id=allergy.id,
        details={"patient_id": str(patient_id), "allergen": allergy.allergen},
    )
    db.delete(allergy)
    db.commit()
    return None


# ── Prescription safety checks ──────────────────────────────────────────────


@router.post("/check-prescription", response_model=SafetyCheckResponse)
def check_prescription_safety(
    payload: SafetyCheckRequest,
    current_user: ClinicStaff = Depends(require_permission("can_manage_prescriptions")),
    db: Session = Depends(get_db),
):
    """Check a proposed prescription against patient allergies and known drug interactions.

    Returns a list of warnings with severity levels.
    """
    actual_clinic_id = current_user.clinic_id
    payload.clinic_id = actual_clinic_id
    patient = (
        db.query(Patient)
        .filter(Patient.id == payload.patient_id, Patient.clinic_id == payload.clinic_id)
        .first()
    )
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    # Gather patient allergies
    allergies = (
        db.query(PatientAllergy)
        .filter(PatientAllergy.patient_id == payload.patient_id, PatientAllergy.clinic_id == payload.clinic_id)
        .all()
    )
    allergy_names = [a.allergen for a in allergies]

    # Gather medicine names and compositions
    medicine_names = [m.medicine_name for m in payload.medicines]
    compositions = [m.composition for m in payload.medicines if m.composition]

    # Check for allergy conflicts
    allergy_warnings = check_allergy_conflicts(medicine_names, compositions, allergy_names)

    # Check for drug-drug interactions
    interaction_warnings = check_drug_drug_interactions(medicine_names, compositions)

    # Combine warnings
    all_warnings = [
        InteractionWarningSchema(
            drug_a=w.drug_a,
            drug_b=w.drug_b,
            severity=w.severity,
            description=w.description,
            category=w.category,
        )
        for w in allergy_warnings + interaction_warnings
    ]

    return SafetyCheckResponse(
        patient_id=payload.patient_id,
        has_warnings=len(all_warnings) > 0,
        warnings=all_warnings,
        allergies_checked=len(allergy_names),
        medicines_checked=len(medicine_names),
    )


# ── Standalone drug interaction check ───────────────────────────────────────


@router.post("/check-interactions", response_model=list[InteractionWarningSchema])
def check_interactions(
    payload: DrugInteractionCheckRequest,
    token: dict = Depends(get_current_user_token),
):
    """Check a list of medicines for known drug-drug interactions.

    Does not require a patient context — useful for quick lookups.
    """
    warnings = check_drug_drug_interactions(
        payload.medicine_names,
        payload.compositions,
    )
    return [
        InteractionWarningSchema(
            drug_a=w.drug_a,
            drug_b=w.drug_b,
            severity=w.severity,
            description=w.description,
            category=w.category,
        )
        for w in warnings
    ]
