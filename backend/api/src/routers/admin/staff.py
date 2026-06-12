from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession
from uuid import UUID

from ...database import get_db
from ...hospital_models import RoleTemplate, StaffInvite, StaffShift, AttendanceLog
from ...hospital_schemas import (
    RoleTemplateResponse, RoleTemplateCreate,
    StaffInviteResponse, StaffInviteCreate,
    StaffShiftResponse, StaffShiftCreate,
    AttendanceLogResponse, AttendanceLogCreate,
    PaginatedResponse
)
from ...admin_context import AdminContext, get_admin_context, log_admin_action, PaginationParams
from sqlalchemy import select, func

router = APIRouter(prefix="", tags=["Admin: Staff Lifecycle"])

# --- Role Templates ---
@router.get("/role-templates", response_model=PaginatedResponse[RoleTemplateResponse])
async def get_role_templates(
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(RoleTemplate).filter(RoleTemplate.org_id == ctx.org_id)
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)

@router.post("/role-templates", response_model=RoleTemplateResponse, status_code=status.HTTP_201_CREATED)
async def create_role_template(
    payload: RoleTemplateCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin:
        raise HTTPException(status_code=403, detail="Only Owners/Admins can create roles.")
    role = RoleTemplate(**payload.model_dump())
    db.add(role)
    await db.flush()
    await log_admin_action(db, ctx, "RoleTemplate", "create", str(role.id))
    await db.commit()
    await db.refresh(role)
    return role

@router.patch("/role-templates/{role_id}", response_model=RoleTemplateResponse)
async def update_role_template(
    role_id: UUID,
    payload: RoleTemplateCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin:
        raise HTTPException(status_code=403, detail="Only Owners/Admins can edit roles.")
    role = (await db.execute(select(RoleTemplate).filter(RoleTemplate.id == role_id, RoleTemplate.org_id == ctx.org_id))).scalars().first()
    if not role:
        raise HTTPException(status_code=404, detail="Role not found")
    if role.is_system:
        raise HTTPException(status_code=403, detail="Cannot edit system roles")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(role, key, value)
    await log_admin_action(db, ctx, "RoleTemplate", "update", str(role.id))
    await db.commit()
    await db.refresh(role)
    return role


# --- Staff Invites ---
@router.get("/invites", response_model=PaginatedResponse[StaffInviteResponse])
async def get_invites(
    branch_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(StaffInvite).filter(StaffInvite.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(StaffInvite.branch_id == ctx.branch_id)
    elif branch_id:
        query = query.filter(StaffInvite.branch_id == branch_id)
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)

@router.post("/invites", response_model=StaffInviteResponse, status_code=status.HTTP_201_CREATED)
async def create_invite(
    payload: StaffInviteCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin and payload.branch_id != ctx.branch_id:
        raise HTTPException(status_code=403, detail="Cannot invite to another branch.")
    # Dummy token hash for now
    import secrets
    import datetime
    token = secrets.token_urlsafe(32)
    expires = datetime.datetime.utcnow() + datetime.timedelta(days=7)
    invite = StaffInvite(**payload.model_dump(), invited_by=ctx.staff.id, token_hash=token, expires_at=expires)
    db.add(invite)
    await db.flush()
    await log_admin_action(db, ctx, "StaffInvite", "create", str(invite.id))
    await db.commit()
    await db.refresh(invite)
    return invite

@router.patch("/invites/{invite_id}", response_model=StaffInviteResponse)
async def update_invite(
    invite_id: UUID,
    payload: StaffInviteCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(StaffInvite).filter(StaffInvite.id == invite_id, StaffInvite.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(StaffInvite.branch_id == ctx.branch_id)
    invite = (await db.execute(query)).scalars().first()
    if not invite:
        raise HTTPException(status_code=404, detail="Invite not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(invite, key, value)
    await log_admin_action(db, ctx, "StaffInvite", "update", str(invite.id))
    await db.commit()
    await db.refresh(invite)
    return invite


# --- Staff Shifts ---
@router.get("/shifts", response_model=PaginatedResponse[StaffShiftResponse])
async def get_shifts(
    branch_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(StaffShift).filter(StaffShift.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(StaffShift.branch_id == ctx.branch_id)
    elif branch_id:
        query = query.filter(StaffShift.branch_id == branch_id)
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)

@router.post("/shifts", response_model=StaffShiftResponse, status_code=status.HTTP_201_CREATED)
async def create_shift(
    payload: StaffShiftCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin and payload.branch_id != ctx.branch_id:
        raise HTTPException(status_code=403, detail="Cannot assign shift in another branch.")
    shift = StaffShift(**payload.model_dump())
    db.add(shift)
    await db.flush()
    await log_admin_action(db, ctx, "StaffShift", "create", str(shift.id))
    await db.commit()
    await db.refresh(shift)
    return shift

@router.patch("/shifts/{shift_id}", response_model=StaffShiftResponse)
async def update_shift(
    shift_id: UUID,
    payload: StaffShiftCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(StaffShift).filter(StaffShift.id == shift_id, StaffShift.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(StaffShift.branch_id == ctx.branch_id)
    shift = (await db.execute(query)).scalars().first()
    if not shift:
        raise HTTPException(status_code=404, detail="Shift not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(shift, key, value)
    await log_admin_action(db, ctx, "StaffShift", "update", str(shift.id))
    await db.commit()
    await db.refresh(shift)
    return shift


# --- Attendance Logs ---
@router.get("/attendance", response_model=PaginatedResponse[AttendanceLogResponse])
async def get_attendance(
    branch_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(AttendanceLog).filter(AttendanceLog.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(AttendanceLog.branch_id == ctx.branch_id)
    elif branch_id:
        query = query.filter(AttendanceLog.branch_id == branch_id)
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)

@router.post("/attendance", response_model=AttendanceLogResponse, status_code=status.HTTP_201_CREATED)
async def create_attendance(
    payload: AttendanceLogCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin and payload.branch_id != ctx.branch_id:
        raise HTTPException(status_code=403, detail="Cannot log attendance in another branch.")
    att = AttendanceLog(**payload.model_dump())
    db.add(att)
    await db.flush()
    await log_admin_action(db, ctx, "AttendanceLog", "create", str(att.id))
    await db.commit()
    await db.refresh(att)
    return att

@router.patch("/attendance/{att_id}", response_model=AttendanceLogResponse)
async def update_attendance(
    att_id: UUID,
    payload: AttendanceLogCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(AttendanceLog).filter(AttendanceLog.id == att_id, AttendanceLog.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(AttendanceLog.branch_id == ctx.branch_id)
    att = (await db.execute(query)).scalars().first()
    if not att:
        raise HTTPException(status_code=404, detail="Attendance record not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(att, key, value)
    await log_admin_action(db, ctx, "AttendanceLog", "update", str(att.id))
    await db.commit()
    await db.refresh(att)
    return att
