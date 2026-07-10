"""Staff router with strict clinic isolation."""
from __future__ import annotations

from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import ClinicStaff
from ..schemas import StaffCreateRequest, StaffResponse, StaffUpdate
from ..security import get_current_staff_user, require_doctor_user
from sqlalchemy import select

router = APIRouter()


def _normalize_permissions(permissions: dict[str, bool] | None) -> dict[str, bool]:
    normalized = dict(permissions or {})

    if "can_add_vitals" in normalized and "can_record_vitals" not in normalized:
        normalized["can_record_vitals"] = bool(normalized["can_add_vitals"])
    if "can_record_vitals" in normalized and "can_add_vitals" not in normalized:
        normalized["can_add_vitals"] = bool(normalized["can_record_vitals"])

    if "can_view_billing" in normalized and "can_manage_billing" not in normalized:
        normalized["can_manage_billing"] = bool(normalized["can_view_billing"])
    if "can_manage_billing" in normalized and "can_view_billing" not in normalized:
        normalized["can_view_billing"] = bool(normalized["can_manage_billing"])

    return normalized


def _ensure_staff_admin_access(current_user: ClinicStaff) -> None:
    permissions = current_user.permissions or {}
    if current_user.role == "Doctor" or bool(permissions.get("can_manage_branch_admin", False)):
        return
    raise HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="You do not have permission to manage clinic staff.",
    )


def _validate_requested_clinic_scope(
    current_user: ClinicStaff,
    clinic_id: UUID | None,
) -> None:
    if clinic_id is not None and clinic_id != current_user.clinic_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Requested clinic scope does not match the authenticated user.",
        )


def _as_staff_response(staff: ClinicStaff) -> StaffResponse:
    permissions = _normalize_permissions(staff.permissions)
    return StaffResponse(
        id=staff.id,
        clinic_id=staff.clinic_id,
        phone=staff.phone,
        name=staff.name,
        role=staff.role,
        is_active=staff.is_active,
        created_at=staff.created_at,
        permissions=permissions,
        can_add_patient=bool(permissions.get("can_add_patient", False)),
        can_manage_appointments=bool(permissions.get("can_manage_appointments", False)),
        can_manage_billing=bool(
            permissions.get("can_manage_billing", permissions.get("can_view_billing", False))
        ),
        can_record_vitals=bool(
            permissions.get("can_record_vitals", permissions.get("can_add_vitals", False))
        ),
        can_manage_lab_tests=bool(permissions.get("can_manage_lab_tests", False)),
        can_manage_branch_admin=bool(permissions.get("can_manage_branch_admin", False)),
    )


@router.get("/", response_model=list[StaffResponse])
async def list_staff(
    clinic_id: UUID | None = Query(None),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=100, ge=1, le=200),
    current_user: ClinicStaff = Depends(get_current_staff_user),
    db: AsyncSession = Depends(get_db),
):
    _ensure_staff_admin_access(current_user)
    _validate_requested_clinic_scope(current_user, clinic_id)

    staff_members = (
        (await db.execute(select(ClinicStaff)
        .filter(ClinicStaff.clinic_id == current_user.clinic_id)
        .order_by(ClinicStaff.name.asc(), ClinicStaff.id.asc())
        .offset(skip)
        .limit(limit))).scalars().all()
    )
    return [_as_staff_response(item) for item in staff_members]


@router.post("/", response_model=StaffResponse, status_code=status.HTTP_201_CREATED)
async def create_staff(
    payload: StaffCreateRequest,
    current_user: ClinicStaff = Depends(require_doctor_user),
    db: AsyncSession = Depends(get_db),
):
    staff = ClinicStaff(
        clinic_id=current_user.clinic_id,
        phone=payload.phone,
        name=payload.name,
        role=payload.role,
        permissions=_normalize_permissions(payload.permissions),
        is_active=True,
    )
    db.add(staff)
    try:
        await db.commit()
    except IntegrityError as exc:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Unable to create staff: {exc}",
        ) from exc
    await db.refresh(staff)
    return _as_staff_response(staff)


@router.put("/{staff_id}", response_model=StaffResponse)
async def update_staff(
    staff_id: UUID,
    clinic_id: UUID | None = Query(None),
    payload: StaffUpdate | None = None,
    current_user: ClinicStaff = Depends(get_current_staff_user),
    db: AsyncSession = Depends(get_db),
):
    _ensure_staff_admin_access(current_user)
    _validate_requested_clinic_scope(current_user, clinic_id)

    staff = (
        (await db.execute(select(ClinicStaff)
        .filter(ClinicStaff.id == staff_id, ClinicStaff.clinic_id == current_user.clinic_id))).scalars().first()
    )
    if not staff:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Staff member not found")

    if payload is not None:
        updates = payload.model_dump(exclude_unset=True)
        if "permissions" in updates and updates["permissions"] is not None:
            perm_obj = updates["permissions"]
            updates["permissions"] = _normalize_permissions(
                perm_obj.model_dump() if hasattr(perm_obj, "model_dump") else dict(perm_obj)
            )
        for field, value in updates.items():
            setattr(staff, field, value)

    try:
        await db.commit()
    except IntegrityError as exc:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Unable to update staff: {exc}",
        ) from exc
    await db.refresh(staff)
    return _as_staff_response(staff)


@router.delete("/{staff_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_staff(
    staff_id: UUID,
    clinic_id: UUID | None = Query(None),
    current_user: ClinicStaff = Depends(get_current_staff_user),
    db: AsyncSession = Depends(get_db),
):
    _ensure_staff_admin_access(current_user)
    _validate_requested_clinic_scope(current_user, clinic_id)

    staff = (
        (await db.execute(select(ClinicStaff)
        .filter(ClinicStaff.id == staff_id, ClinicStaff.clinic_id == current_user.clinic_id))).scalars().first()
    )
    if not staff:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Staff member not found")

    await db.delete(staff)
    await db.commit()
    return None
