"""Audit Log router — read-only query interface for server-side audit trails.

Only Doctors or staff with ``can_manage_branch_admin`` can view logs.
"""
from __future__ import annotations

from typing import Optional
from uuid import UUID

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import AuditLog, ClinicStaff
from ..permissions import require_permission
from ..schemas import AuditLogResponse
from sqlalchemy import select

router = APIRouter()


@router.get("/", response_model=list[AuditLogResponse])
async def list_audit_logs(
    clinic_id: UUID | None = Query(default=None),
    staff_id: Optional[UUID] = Query(default=None),
    entity_type: Optional[str] = Query(default=None),
    entity_id: Optional[str] = Query(default=None),
    action: Optional[str] = Query(default=None),
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=100, ge=1, le=200),
    current_user: ClinicStaff = Depends(require_permission("can_manage_branch_admin")),
    db: AsyncSession = Depends(get_db),
):
    """Query audit logs with optional filters.

    Supports filtering by staff member, entity type, entity ID, and action.
    Results are ordered newest-first.
    """
    actual_clinic_id = current_user.clinic_id
    query = select(AuditLog).filter(AuditLog.clinic_id == actual_clinic_id)
    if staff_id:
        query = query.filter(AuditLog.staff_id == staff_id)
    if entity_type:
        query = query.filter(AuditLog.entity_type == entity_type)
    if entity_id:
        query = query.filter(AuditLog.entity_id == entity_id)
    if action:
        query = query.filter(AuditLog.action == action)

    query = query.order_by(AuditLog.created_at.desc(), AuditLog.id.asc())
    return (await db.execute(query.offset(skip).limit(limit))).scalars().all()
