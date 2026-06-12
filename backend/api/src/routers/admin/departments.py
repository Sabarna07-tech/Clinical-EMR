from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.ext.asyncio import AsyncSession
from uuid import UUID

from ...database import get_db
from ...hospital_models import Department
from ...hospital_schemas import DepartmentResponse, DepartmentCreate, PaginatedResponse
from ...admin_context import AdminContext, get_admin_context, log_admin_action, PaginationParams
from sqlalchemy import select, func

router = APIRouter(prefix="/departments", tags=["Admin: Departments"])


@router.get("", response_model=PaginatedResponse[DepartmentResponse])
async def get_departments(
    branch_id: UUID | None = None,
    search: str | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    """List departments. Branch Admin only sees their own branch."""
    query = select(Department).filter(Department.org_id == ctx.org_id)
    
    if not ctx.is_super_admin:
        query = query.filter(Department.branch_id == ctx.branch_id)
    elif branch_id:
        query = query.filter(Department.branch_id == branch_id)
        
    if search:
        query = query.filter(Department.name.ilike(f"%{search}%"))
        
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    
    return PaginatedResponse(
        items=items,
        total=total,
        page=pagination.page,
        size=pagination.size,
    )


@router.post("", response_model=DepartmentResponse, status_code=status.HTTP_201_CREATED)
async def create_department(
    payload: DepartmentCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    """Create a department."""
    if not ctx.is_super_admin and payload.branch_id != ctx.branch_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You can only create departments in your own branch.",
        )
        
    if payload.org_id != ctx.org_id:
        raise HTTPException(status_code=403, detail="Cannot assign to a different org.")
        
    dept = Department(**payload.model_dump())
    db.add(dept)
    await db.flush()
    
    await log_admin_action(db, ctx, "Department", "create", str(dept.id))
    await db.commit()
    await db.refresh(dept)
    return dept


@router.patch("/{dept_id}", response_model=DepartmentResponse)
async def update_department(
    dept_id: UUID,
    payload: DepartmentCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    """Update a department."""
    query = select(Department).filter(
        Department.id == dept_id,
        Department.org_id == ctx.org_id
    )
    
    if not ctx.is_super_admin:
        query = query.filter(Department.branch_id == ctx.branch_id)
        
    dept = (await db.execute(query)).scalars().first()
    if not dept:
        raise HTTPException(status_code=404, detail="Department not found")
        
    update_data = payload.model_dump(exclude_unset=True)
    if "branch_id" in update_data and not ctx.is_super_admin and update_data["branch_id"] != ctx.branch_id:
         raise HTTPException(status_code=403, detail="Cannot move department to another branch.")
         
    for key, value in update_data.items():
        setattr(dept, key, value)
        
    await log_admin_action(db, ctx, "Department", "update", str(dept.id))
    await db.commit()
    await db.refresh(dept)
    return dept
