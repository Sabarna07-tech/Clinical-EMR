from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession
from uuid import UUID

from ...database import get_db
from ...hospital_models import AccessLog
from ...hospital_schemas import AccessLogResponse, PaginatedResponse
from ...admin_context import AdminContext, get_admin_context, PaginationParams
from sqlalchemy import select, func

router = APIRouter(prefix="/compliance", tags=["Admin: Compliance"])


@router.get("/access-logs", response_model=PaginatedResponse[AccessLogResponse])
async def get_access_logs(
    resource_type: str | None = None,
    action: str | None = None,
    staff_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    """View audit access logs (Owner/Admin only)."""
    if not ctx.is_super_admin:
        raise HTTPException(status_code=403, detail="Only Owners/Admins can view org-wide compliance logs.")
        
    query = select(AccessLog).filter(AccessLog.org_id == ctx.org_id)
    
    if resource_type:
        query = query.filter(AccessLog.resource_type == resource_type)
    if action:
        query = query.filter(AccessLog.action == action)
    if staff_id:
        query = query.filter(AccessLog.staff_id == staff_id)
        
    # Default sort by newest first
    query = query.order_by(AccessLog.created_at.desc())
        
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    
    return PaginatedResponse(
        items=items,
        total=total,
        page=pagination.page,
        size=pagination.size,
    )
