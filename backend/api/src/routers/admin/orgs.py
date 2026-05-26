from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from uuid import UUID

from ...database import get_db
from ...hospital_models import HospitalOrganization
from ...hospital_schemas import HospitalOrganizationResponse, HospitalOrganizationCreate, PaginatedResponse
from ...admin_context import AdminContext, get_admin_context, log_admin_action

router = APIRouter(prefix="/orgs", tags=["Admin: Organization"])


@router.get("", response_model=PaginatedResponse[HospitalOrganizationResponse])
def get_organizations(
    ctx: AdminContext = Depends(get_admin_context),
    db: Session = Depends(get_db),
):
    """Get the organization for the current admin."""
    # A staff member is generally tied to one organization through their clinic->branch mapping.
    # Therefore, we just return that organization.
    org = db.query(HospitalOrganization).filter(HospitalOrganization.id == ctx.org_id).first()
    if not org:
        return PaginatedResponse(items=[], total=0, page=1, size=20)
        
    return PaginatedResponse(
        items=[org],
        total=1,
        page=1,
        size=20,
    )


@router.patch("/{org_id}", response_model=HospitalOrganizationResponse)
def update_organization(
    org_id: UUID,
    payload: HospitalOrganizationCreate, # reuse create schema or partial update
    ctx: AdminContext = Depends(get_admin_context),
    db: Session = Depends(get_db),
):
    """Update the organization details (Owner/Admin only)."""
    if not ctx.is_super_admin:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only Owners or Admins can update organization details.",
        )
        
    if org_id != ctx.org_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot update an organization you do not belong to.",
        )
        
    org = db.query(HospitalOrganization).filter(HospitalOrganization.id == org_id).first()
    if not org:
        raise HTTPException(status_code=404, detail="Organization not found")
        
    update_data = payload.model_dump(exclude_unset=True)
    for key, value in update_data.items():
        setattr(org, key, value)
        
    log_admin_action(db, ctx, "HospitalOrganization", "update", str(org.id))
    db.commit()
    db.refresh(org)
    return org
