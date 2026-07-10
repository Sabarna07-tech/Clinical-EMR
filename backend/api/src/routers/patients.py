"""Patients router with strict multi-tenant filtering and JWT authorization."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status, Request
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..admin_context import log_patient_access
from ..database import get_db
from ..models import ClinicStaff, Patient, PatientRelation, PrescriptionOrder, ConsentLog
from ..schemas import PatientCreate, PatientResponse, PatientUpdate, ConsentLogResponse, ConsentToggleRequest, PatientRelationCreate, PatientRelationResponse
from ..security import as_uuid, get_current_user_token, get_current_staff_user
from sqlalchemy import select

router = APIRouter()

def _verify_patient_access(token: dict, requested_patient_id: UUID, requested_clinic_id: UUID | str):
    user_type = token.get("sub_type")
    token_sub = str(token.get("sub"))
    token_clinic = str(token.get("clinic_id"))
    
    if user_type == "patient":
        if token_sub != str(requested_patient_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access other patient's data")
    elif user_type == "staff":
        if token_clinic != str(requested_clinic_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access patients outside your clinic")
    else:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid token type")


@router.get("/me", response_model=PatientResponse)
async def get_me(
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    user_type = token.get("sub_type")
    
    if user_type == "patient":
        patient_id = as_uuid(token.get("sub"))
        patient = (await db.execute(select(Patient).filter(Patient.id == patient_id))).scalars().first()
    elif user_type == "staff":
        # Staff shouldn't really call patient/me, but if they do, we can just fail or return a dummy.
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Staff cannot call patient /me")
    else:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid token type")

    if not patient:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Patient not found.",
        )
    return patient


@router.get("/", response_model=list[PatientResponse])
async def list_patients(
    search: str = "",
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=20, ge=1, le=100),
    staff: ClinicStaff = Depends(get_current_staff_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(Patient).filter(Patient.clinic_id == staff.clinic_id)
    if search:
        safe_search = search.replace("%", r"\%").replace("_", r"\_")
        query = query.filter(Patient.name.ilike(f"%{safe_search}%"))
    query = query.order_by(Patient.name.asc(), Patient.id.asc())
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()


@router.post("/", response_model=PatientResponse, status_code=status.HTTP_201_CREATED)
async def create_patient(
    patient: PatientCreate, 
    staff: ClinicStaff = Depends(get_current_staff_user),
    db: AsyncSession = Depends(get_db)
):
    if str(patient.clinic_id) != str(staff.clinic_id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot create patient for another clinic")

    db_patient = Patient(**patient.model_dump())
    db.add(db_patient)
    try:
        await db.commit()
    except IntegrityError as exc:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Unable to create patient: {exc}",
        ) from exc
    await db.refresh(db_patient)
    return db_patient


@router.get("/{patient_id}", response_model=PatientResponse)
async def get_patient(
    patient_id: UUID,
    request: Request,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db)
):
    patient = (await db.execute(select(Patient).filter(Patient.id == patient_id))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
        
    _verify_patient_access(token, patient_id, patient.clinic_id)

    # HIPAA-style PHI access trail: who opened this patient's chart.
    await log_patient_access(
        db,
        clinic_id=patient.clinic_id,
        token=token,
        patient_id=patient.id,
        ip_address=request.client.host if request.client else None,
        user_agent=request.headers.get("user-agent"),
    )
    return patient


@router.get("/{patient_id}/prescriptions")
async def list_patient_prescriptions(
    patient_id: UUID,
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=50, ge=1, le=100),
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    patient = (await db.execute(select(Patient).filter(Patient.id == patient_id))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    _verify_patient_access(token, patient_id, patient.clinic_id)

    orders = (
        (await db.execute(select(PrescriptionOrder)
        .filter(
            PrescriptionOrder.patient_id == patient_id,
            PrescriptionOrder.clinic_id == patient.clinic_id,
        )
        .order_by(PrescriptionOrder.created_at.desc(), PrescriptionOrder.id.asc())
        .offset(skip)
        .limit(limit))).scalars().all()
    )
    return orders


@router.patch("/{patient_id}", response_model=PatientResponse)
async def update_patient(
    patient_id: UUID,
    update_data: PatientUpdate,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    patient = (await db.execute(select(Patient).filter(Patient.id == patient_id))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    _verify_patient_access(token, patient_id, patient.clinic_id)

    update_dict = update_data.model_dump(exclude_unset=True)
    for key, value in update_dict.items():
        setattr(patient, key, value)
    
    await db.commit()
    await db.refresh(patient)
    return patient


@router.post("/{patient_id}/abha/link", response_model=PatientResponse)
async def link_abha_id(
    patient_id: UUID,
    abha_id: str,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    patient = (await db.execute(select(Patient).filter(Patient.id == patient_id))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")

    _verify_patient_access(token, patient_id, patient.clinic_id)

    # In a real scenario, this would call ABDM / NDHM sandbox to verify OTP.
    patient.abha_id = abha_id
    await db.commit()
    await db.refresh(patient)
    return patient


@router.get("/{patient_id}/family", response_model=list[PatientResponse])
async def get_patient_family(
    patient_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    patient = (await db.execute(select(Patient).filter(Patient.id == patient_id))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
        
    _verify_patient_access(token, patient_id, patient.clinic_id)

    # This fetches proxy accounts for the primary patient.
    relations = (
        (await db.execute(select(PatientRelation)
        .filter(PatientRelation.primary_patient_id == patient_id))).scalars().all()
    )
    
    proxy_ids = [rel.proxy_patient_id for rel in relations]
    if not proxy_ids:
        return []
    
    family_members = (
        (await db.execute(select(Patient)
        .filter(Patient.id.in_(proxy_ids), Patient.clinic_id == patient.clinic_id))).scalars().all()
    )
    
    return family_members


@router.post("/{patient_id}/family", response_model=PatientRelationResponse, status_code=status.HTTP_201_CREATED)
async def add_patient_family(
    patient_id: UUID,
    relation_data: PatientRelationCreate,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    patient = (await db.execute(select(Patient).filter(Patient.id == patient_id))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
        
    _verify_patient_access(token, patient_id, patient.clinic_id)
    
    proxy_id = relation_data.proxy_patient_id
    if not proxy_id:
        if not relation_data.phone or not relation_data.name:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Must provide either proxy_patient_id or phone and name")
        # Create a new patient as proxy
        new_proxy = Patient(
            clinic_id=patient.clinic_id,
            name=relation_data.name,
            phone=relation_data.phone
        )
        db.add(new_proxy)
        await db.flush()
        proxy_id = new_proxy.id
        
    relation = PatientRelation(
        primary_patient_id=patient_id,
        proxy_patient_id=proxy_id,
        relationship_type=relation_data.relationship_type,
        access_level=relation_data.access_level
    )
    db.add(relation)
    await db.commit()
    await db.refresh(relation)
    return relation


@router.get("/{patient_id}/consents", response_model=list[ConsentLogResponse])
async def get_patient_consents(
    patient_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    patient = (await db.execute(select(Patient).filter(Patient.id == patient_id))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
        
    _verify_patient_access(token, patient_id, patient.clinic_id)
    
    consents = (await db.execute(select(ConsentLog).filter(ConsentLog.patient_id == patient_id))).scalars().all()
    return consents


@router.post("/{patient_id}/consents", response_model=ConsentLogResponse)
async def toggle_patient_consent(
    patient_id: UUID,
    toggle_data: ConsentToggleRequest,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    patient = (await db.execute(select(Patient).filter(Patient.id == patient_id))).scalars().first()
    if not patient:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Patient not found")
        
    _verify_patient_access(token, patient_id, patient.clinic_id)
    
    consent = (await db.execute(select(ConsentLog).filter(
        ConsentLog.patient_id == patient_id,
        ConsentLog.consent_type == toggle_data.consent_type
    ))).scalars().first()
    
    if not consent:
        consent = ConsentLog(
            patient_id=patient_id,
            clinic_id=patient.clinic_id,
            consent_type=toggle_data.consent_type,
            status=toggle_data.status
        )
        db.add(consent)
    else:
        consent.status = toggle_data.status
        if toggle_data.status == "revoked":
            from datetime import datetime, timezone
            consent.revoked_at = datetime.now(timezone.utc)
            
    await db.commit()
    await db.refresh(consent)
    return consent
