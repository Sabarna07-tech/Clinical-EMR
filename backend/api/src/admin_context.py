"""Admin context dependencies and utilities for hospital admin APIs."""
from dataclasses import dataclass
from typing import Any
from uuid import UUID

from fastapi import Depends, HTTPException, Request, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from .database import get_db
from .hospital_models import AccessLog, Branch, HospitalOrganization
from .models import ClinicStaff
from .permissions import require_admin_or_branch_admin
from sqlalchemy import select


@dataclass
class AdminContext:
    staff: ClinicStaff
    org_id: UUID
    branch_id: UUID | None
    is_super_admin: bool


async def get_admin_context(
    request: Request,
    staff: ClinicStaff = Depends(require_admin_or_branch_admin()),
    db: AsyncSession = Depends(get_db),
) -> AdminContext:
    """Resolve the user's organization and branch based on their clinic_id.
    
    If the user is an Owner or Admin, they are considered a 'super admin' for their org.
    Otherwise, they are restricted to their specific branch.
    """
    if not staff.clinic_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Staff member is not associated with any clinic.",
        )

    branch = (await db.execute(select(Branch).filter(Branch.clinic_id == staff.clinic_id))).scalars().first()
    if not branch:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Staff clinic is not mapped to a hospital branch.",
        )

    is_super = staff.role in ("Owner", "Admin")

    # Attach context to request state for use in audit logging
    ctx = AdminContext(
        staff=staff,
        org_id=branch.org_id,
        branch_id=None if is_super else branch.id,
        is_super_admin=is_super,
    )
    request.state.admin_context = ctx
    return ctx


async def log_admin_action(
    db: AsyncSession,
    ctx: AdminContext,
    resource_type: str,
    action: str,
    resource_id: str | None = None,
    ip_address: str | None = None,
    user_agent: str | None = None,
) -> None:
    """Write an audit log entry for an admin action."""
    log_entry = AccessLog(
        org_id=ctx.org_id,
        staff_id=ctx.staff.id,
        patient_id=None,
        resource_type=resource_type,
        resource_id=resource_id,
        action=action,
        ip_address=ip_address,
        user_agent=user_agent,
    )
    db.add(log_entry)
    await db.flush()


@dataclass
class PaginationParams:
    page: int = Query(1, ge=1)
    size: int = Query(20, ge=1, le=100)

    @property
    def offset(self) -> int:
        return (self.page - 1) * self.size


async def log_patient_access(
    db: AsyncSession,
    *,
    clinic_id,
    token: dict,
    patient_id,
    resource_type: str = "patient_chart",
    action: str = "view",
    ip_address: str | None = None,
    user_agent: str | None = None,
) -> None:
    """Record PHI access (e.g. viewing a patient chart) in the AccessLog.

    Silently no-ops when the clinic is not mapped to a hospital branch/org,
    so single-clinic deployments without the hospital hierarchy still work.
    """
    branch = (
        (await db.execute(select(Branch).filter(Branch.clinic_id == clinic_id)))
        .scalars()
        .first()
    )
    if not branch:
        return

    staff_id = None
    if token.get("sub_type") == "staff":
        try:
            staff_id = UUID(str(token.get("sub")))
        except (ValueError, TypeError):
            staff_id = None

    entry = AccessLog(
        org_id=branch.org_id,
        staff_id=staff_id,
        patient_id=patient_id,
        resource_type=resource_type,
        resource_id=str(patient_id),
        action=action,
        ip_address=ip_address,
        user_agent=user_agent,
    )
    db.add(entry)
    await db.commit()
