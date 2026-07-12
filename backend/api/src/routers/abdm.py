from __future__ import annotations
from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from ..abdm import AbdmError, AbdmGateway, abdm_enabled, get_abdm_client
from ..abdm_schemas import AbhaOtpRequest, AbhaOtpVerify
from ..audit import log_audit
from ..database import get_db
from ..models import ClinicStaff, Patient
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
