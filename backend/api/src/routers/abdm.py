from __future__ import annotations
from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload
from ..abdm import AbdmError, AbdmGateway, abdm_enabled, get_abdm_client
from ..abdm_models import AbdmCareContext
from ..abdm_schemas import AbhaOtpRequest, AbhaOtpVerify, CareContextRequest, HipRecordRequest
from ..audit import log_audit
from ..database import get_db
from ..fhir import build_bundle
from ..lab_models import LabOrder, LabOrderItem
from ..models import ClinicStaff, ConsentLog, Patient, PrescriptionOrder, ReportRecord, VitalSign, Visit
from ..permissions import require_permission
from ..security import limiter

router = APIRouter()
def _enabled():
    if not abdm_enabled(): raise HTTPException(status.HTTP_404_NOT_FOUND, "ABDM integration is disabled")
async def _patient(db, patient_id, clinic_id):
    patient = (await db.execute(select(Patient).where(Patient.id == patient_id, Patient.clinic_id == clinic_id))).scalars().first()
    if not patient: raise HTTPException(404, "Patient not found")
    return patient

@router.post("/abha/otp/request")
@limiter.limit("10/minute")
async def request_abha_otp(request: Request, payload: AbhaOtpRequest, staff: ClinicStaff = Depends(require_permission("can_manage_lab_tests")), db: AsyncSession = Depends(get_db), client: AbdmGateway = Depends(get_abdm_client)):
    _enabled(); patient = await _patient(db, payload.patient_id, staff.clinic_id)
    try: txn = await client.request_otp(patient_reference=patient.phone, channel=payload.channel)
    except AbdmError as exc: raise HTTPException(502, "ABDM OTP request failed") from exc
    return {"transaction_id": txn}

@router.post("/abha/otp/verify")
@limiter.limit("10/minute")
async def verify_abha_otp(request: Request, payload: AbhaOtpVerify, staff: ClinicStaff = Depends(require_permission("can_manage_lab_tests")), db: AsyncSession = Depends(get_db), client: AbdmGateway = Depends(get_abdm_client)):
    _enabled(); patient = await _patient(db, payload.patient_id, staff.clinic_id)
    try: profile = await client.verify_otp(transaction_id=payload.transaction_id, otp=payload.otp)
    except AbdmError as exc: raise HTTPException(400, "ABHA verification failed") from exc
    patient.abha_id, patient.abha_address = profile.abha_id, profile.abha_address
    await log_audit(db, staff_id=staff.id, clinic_id=staff.clinic_id, action="verify_abha", entity_type="patient", entity_id=patient.id)
    await db.commit(); return {"abha_id": profile.abha_id, "abha_address": profile.abha_address}

@router.post("/care-contexts", status_code=201)
async def link_care_context(payload: CareContextRequest, staff: ClinicStaff = Depends(require_permission("can_manage_lab_tests")), db: AsyncSession = Depends(get_db), client: AbdmGateway = Depends(get_abdm_client)):
    _enabled(); patient = await _patient(db, payload.patient_id, staff.clinic_id)
    if not patient.abha_address: raise HTTPException(400, "Patient has no verified ABHA address")
    context = AbdmCareContext(clinic_id=staff.clinic_id, patient_id=patient.id, reference=payload.reference)
    try: context.gateway_link_ref = await client.link_care_context(abha_address=patient.abha_address, care_context_reference=payload.reference)
    except AbdmError as exc: raise HTTPException(502, "ABDM care-context link failed") from exc
    db.add(context); await db.commit(); return {"reference": context.reference, "gateway_link_ref": context.gateway_link_ref}

@router.post("/hip/records")
async def serve_hip_records(payload: HipRecordRequest, staff: ClinicStaff = Depends(require_permission("can_manage_lab_tests")), db: AsyncSession = Depends(get_db)):
    _enabled(); patient = await _patient(db, payload.patient_id, staff.clinic_id)
    consent = (await db.execute(select(ConsentLog).where(ConsentLog.patient_id == patient.id, ConsentLog.clinic_id == staff.clinic_id, ConsentLog.consent_type == "abdm_data_share", ConsentLog.status == "granted", ConsentLog.artifact_ref == payload.consent_artifact_ref))).scalars().first()
    if not consent: raise HTTPException(403, "A matching active ABDM consent artefact is required")
    visits = (await db.execute(select(Visit).where(Visit.patient_id == patient.id, Visit.clinic_id == staff.clinic_id))).scalars().all()
    prescriptions = (await db.execute(select(PrescriptionOrder).options(selectinload(PrescriptionOrder.items)).where(PrescriptionOrder.patient_id == patient.id, PrescriptionOrder.clinic_id == staff.clinic_id))).scalars().all()
    reports = (await db.execute(select(ReportRecord).where(ReportRecord.patient_id == patient.id, ReportRecord.clinic_id == staff.clinic_id, ReportRecord.is_deleted.is_(False)))).scalars().all()
    vitals = (await db.execute(select(VitalSign).where(VitalSign.patient_id == patient.id, VitalSign.clinic_id == staff.clinic_id))).scalars().all()
    labs = (await db.execute(select(LabOrder).options(selectinload(LabOrder.items).selectinload(LabOrderItem.result)).where(LabOrder.patient_id == patient.id, LabOrder.clinic_id == staff.clinic_id))).scalars().all()
    bundle = build_bundle(patient=patient, visits=visits, prescriptions=prescriptions, reports=reports, vitals=vitals, lab_orders=labs)
    await log_audit(db, staff_id=staff.id, clinic_id=staff.clinic_id, action="share_abdm_records", entity_type="patient", entity_id=patient.id, details={"consent_artifact_ref": payload.consent_artifact_ref})
    await db.commit(); return bundle
