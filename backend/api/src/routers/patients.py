"""Patients router with strict multi-tenant filtering."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..database import get_db
from ..models import Patient
from ..schemas import PatientCreate, PatientResponse

router = APIRouter()


@router.get("/me", response_model=PatientResponse)
def get_me(
    clinic_id: UUID = Query(...),
    patient_id: UUID | None = Query(default=None),
    db: Session = Depends(get_db),
):
    if patient_id is not None:
        patient = (
            db.query(Patient)
            .filter(Patient.clinic_id == clinic_id, Patient.id == patient_id)
            .first()
        )
    else:
        patient = db.query(Patient).filter(Patient.clinic_id == clinic_id).first()

    if not patient:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No patient records found for this clinic.",
        )
    return patient


@router.get("/", response_model=list[PatientResponse])
def list_patients(
    clinic_id: UUID = Query(...),
    search: str = "",
    skip: int = 0,
    limit: int = 20,
    db: Session = Depends(get_db),
):
    query = db.query(Patient).filter(Patient.clinic_id == clinic_id)
    if search:
        safe_search = search.replace("%", r"\%").replace("_", r"\_")
        query = query.filter(Patient.name.ilike(f"%{safe_search}%"))
    return query.offset(skip).limit(limit).all()


@router.post("/", response_model=PatientResponse, status_code=status.HTTP_201_CREATED)
def create_patient(patient: PatientCreate, db: Session = Depends(get_db)):
    db_patient = Patient(**patient.model_dump())
    db.add(db_patient)
    try:
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Unable to create patient: {exc}",
        ) from exc
    db.refresh(db_patient)
    return db_patient


@router.get("/{patient_id}", response_model=PatientResponse)
def get_patient(patient_id: UUID, clinic_id: UUID = Query(...), db: Session = Depends(get_db)):
    patient = (
        db.query(Patient)
        .filter(Patient.id == patient_id, Patient.clinic_id == clinic_id)
        .first()
    )
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
    return patient


@router.get("/{patient_id}/prescriptions")
def list_patient_prescriptions(patient_id: UUID, clinic_id: UUID = Query(...)):
    return {"clinic_id": str(clinic_id), "patient_id": str(patient_id), "items": []}
