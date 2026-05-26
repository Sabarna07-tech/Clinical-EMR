from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from uuid import UUID

from ...database import get_db
from ...hospital_models import AccessLog
from ...hospital_schemas import AccessLogResponse, PaginatedResponse
from ...admin_context import AdminContext, get_admin_context, PaginationParams

router = APIRouter(prefix="/compliance", tags=["Admin: Compliance"])


@router.get("/access-logs", response_model=PaginatedResponse[AccessLogResponse])
def get_access_logs(
    resource_type: str | None = None,
    action: str | None = None,
    staff_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: Session = Depends(get_db),
):
    """View audit access logs (Owner/Admin only)."""
    if not ctx.is_super_admin:
        raise HTTPException(status_code=403, detail="Only Owners/Admins can view org-wide compliance logs.")
        
    query = db.query(AccessLog).filter(AccessLog.org_id == ctx.org_id)
    
    if resource_type:
        query = query.filter(AccessLog.resource_type == resource_type)
    if action:
        query = query.filter(AccessLog.action == action)
    if staff_id:
        query = query.filter(AccessLog.staff_id == staff_id)
        
    # Default sort by newest first
    query = query.order_by(AccessLog.created_at.desc())
        
    total = query.count()
    items = query.offset(pagination.offset).limit(pagination.size).all()
    
    return PaginatedResponse(
        items=items,
        total=total,
        page=pagination.page,
        size=pagination.size,
    )
