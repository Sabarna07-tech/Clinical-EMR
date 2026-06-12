from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession
from uuid import UUID

from ...database import get_db
from ...hospital_models import Branch
from ...hospital_schemas import BranchResponse, BranchCreate, PaginatedResponse
from ...admin_context import AdminContext, get_admin_context, log_admin_action, PaginationParams
from sqlalchemy import select, func

router = APIRouter(prefix="/branches", tags=["Admin: Branches"])


@router.get("", response_model=PaginatedResponse[BranchResponse])
async def get_branches(
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    """List branches. Owner sees all; Branch Admin sees only theirs."""
    query = select(Branch).filter(Branch.org_id == ctx.org_id)
    
    if not ctx.is_super_admin:
        query = query.filter(Branch.id == ctx.branch_id)
        
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    
    return PaginatedResponse(
        items=items,
        total=total,
        page=pagination.page,
        size=pagination.size,
    )


@router.post("", response_model=BranchResponse, status_code=status.HTTP_201_CREATED)
async def create_branch(
    payload: BranchCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    """Create a new branch (Owner/Admin only)."""
    if not ctx.is_super_admin:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only Owners or Admins can create branches.",
        )
        
    if payload.org_id != ctx.org_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Cannot create a branch for a different organization.",
        )
        
    branch = Branch(**payload.model_dump())
    db.add(branch)
    await db.flush()
    
    await log_admin_action(db, ctx, "Branch", "create", str(branch.id))
    await db.commit()
    await db.refresh(branch)
    return branch


@router.patch("/{branch_id}", response_model=BranchResponse)
async def update_branch(
    branch_id: UUID,
    payload: BranchCreate, # partial update using Create schema fields
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    """Update a branch. Owner can update any; Branch admin can update theirs."""
    if not ctx.is_super_admin and branch_id != ctx.branch_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You can only manage your own branch.",
        )
        
    branch = (await db.execute(select(Branch).filter(
        Branch.id == branch_id,
        Branch.org_id == ctx.org_id
    ))).scalars().first()
    
    if not branch:
        raise HTTPException(status_code=404, detail="Branch not found")
        
    update_data = payload.model_dump(exclude_unset=True)
    # prevent re-assigning org_id to a different org
    if "org_id" in update_data and update_data["org_id"] != ctx.org_id:
        raise HTTPException(status_code=403, detail="Cannot change org_id")
        
    for key, value in update_data.items():
        setattr(branch, key, value)
        
    await log_admin_action(db, ctx, "Branch", "update", str(branch.id))
    await db.commit()
    await db.refresh(branch)
    return branch
