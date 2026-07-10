"""Visits router with strict clinic isolation."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import ClinicStaff, Patient, Visit
from ..schemas import VisitCreate, VisitResponse
from ..security import get_current_user_token, verify_patient_access
from sqlalchemy import select

router = APIRouter()


@router.post("/visits", response_model=VisitResponse, status_code=status.HTTP_201_CREATED)
async def create_visit(visit_input: VisitCreate, db: AsyncSession = Depends(get_db), token: dict = Depends(get_current_user_token)):
    visit_input.clinic_id = UUID(str(token.get("clinic_id")))
    verify_patient_access(token, visit_input.patient_id, visit_input.clinic_id)
    patient = (

        (await db.execute(select(Patient)
        .filter(Patient.id == visit_input.patient_id, Patient.clinic_id == visit_input.clinic_id))).scalars().first()
    )
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    doctor = (
        (await db.execute(select(ClinicStaff)
        .filter(
            ClinicStaff.id == visit_input.doctor_id,
            ClinicStaff.clinic_id == visit_input.clinic_id,
            ClinicStaff.role == "Doctor",
        ))).scalars().first()
    )
    if not doctor:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Doctor not found")

    visit = Visit(**visit_input.model_dump())
    db.add(visit)
    try:
        await db.commit()
    except IntegrityError as exc:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Unable to create visit: {exc}",
        ) from exc
    await db.refresh(visit)
    return visit


@router.get("/patients/{patient_id}/visits", response_model=list[VisitResponse])
async def list_patient_visits(
    patient_id: UUID,
    clinic_id: UUID | None = Query(default=None),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
):
    actual_clinic_id = token.get("clinic_id")
    verify_patient_access(token, patient_id, actual_clinic_id)
    # Convert string UUIDs to UUID objects for SQLAlchemy filtering (the raw
    # string trips the UUID bind processor on SQLite); mirrors records.py.
    if isinstance(actual_clinic_id, str):
        actual_clinic_id = UUID(actual_clinic_id)
    patient = (
        (await db.execute(select(Patient)
        .filter(Patient.id == patient_id, Patient.clinic_id == actual_clinic_id))).scalars().first()
    )
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    visits = (
        (await db.execute(select(Visit)
        .filter(Visit.clinic_id == actual_clinic_id, Visit.patient_id == patient_id)
        .order_by(Visit.visit_date.desc(), Visit.id.asc())
        .offset(skip)
        .limit(limit))).scalars().all()
    )
    return visits


@router.get("/patients/me/visits", response_model=list[VisitResponse])
async def list_current_patient_visits(
    clinic_id: UUID | None = Query(default=None),
    patient_id: UUID | None = Query(default=None),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token)
):
    actual_clinic_id = token.get("clinic_id")
    if token.get("sub_type") == "patient":
        patient_id = token.get("sub")

    verify_patient_access(token, patient_id, actual_clinic_id)
    # Convert string UUIDs to UUID objects for SQLAlchemy filtering (the raw
    # string trips the UUID bind processor on SQLite); mirrors records.py.
    if isinstance(actual_clinic_id, str):
        actual_clinic_id = UUID(actual_clinic_id)
    if isinstance(patient_id, str):
        patient_id = UUID(patient_id)
    if patient_id is None:
        patient = (await db.execute(select(Patient).filter(Patient.clinic_id == actual_clinic_id))).scalars().first()
    else:
        patient = (
            (await db.execute(select(Patient)
            .filter(Patient.id == patient_id, Patient.clinic_id == actual_clinic_id))).scalars().first()
        )

    if not patient:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="No patient records found for this clinic.",
        )

    return await list_patient_visits(
        patient.id, clinic_id=actual_clinic_id, skip=skip, limit=limit, db=db, token=token
    )
