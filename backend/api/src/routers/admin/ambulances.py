"""Admin fleet management for ambulances + dispatch-console read model."""
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from uuid import UUID

from ...database import get_db
from ...ambulance_models import Ambulance, AmbulanceRequest, AMBULANCE_STATUSES, AMBULANCE_VEHICLE_TYPES
from ...ambulance_schemas import (
    AmbulanceCreate,
    AmbulanceDriverAssign,
    AmbulanceRequestResponse,
    AmbulanceResponse,
    AmbulanceStatusUpdate,
    AmbulanceUpdate,
)
from ...hospital_schemas import PaginatedResponse
from ...admin_context import AdminContext, get_admin_context, log_admin_action, PaginationParams
from sqlalchemy import select, func

router = APIRouter(prefix="", tags=["Admin: Ambulances"])


def _fleet_query(ctx: AdminContext):
    query = select(Ambulance).filter(Ambulance.clinic_id == ctx.staff.clinic_id)
    if not ctx.is_super_admin:
        query = query.filter(
            (Ambulance.branch_id == ctx.branch_id) | (Ambulance.branch_id.is_(None))
        )
    return query


@router.get("/ambulances", response_model=PaginatedResponse[AmbulanceResponse])
async def list_ambulances(
    status_filter: str | None = None,
    vehicle_type: str | None = None,
    branch_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = _fleet_query(ctx)
    if status_filter:
        query = query.filter(Ambulance.status == status_filter)
    if vehicle_type:
        query = query.filter(Ambulance.vehicle_type == vehicle_type)
    if branch_id:
        query = query.filter(Ambulance.branch_id == branch_id)

    total = (await db.execute(select(func.count()).select_from(query.subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)


@router.post("/ambulances", response_model=AmbulanceResponse, status_code=status.HTTP_201_CREATED)
async def create_ambulance(
    payload: AmbulanceCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if payload.vehicle_type not in AMBULANCE_VEHICLE_TYPES:
        raise HTTPException(status_code=422, detail="Unknown vehicle type")
    if not ctx.is_super_admin and payload.branch_id and payload.branch_id != ctx.branch_id:
        raise HTTPException(status_code=403, detail="Cannot register an ambulance in another branch.")

    data = payload.model_dump()
    data["clinic_id"] = ctx.staff.clinic_id
    ambulance = Ambulance(**data)
    db.add(ambulance)
    try:
        await db.flush()
    except IntegrityError:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="An ambulance with this registration number already exists for this clinic.",
        )

    await log_admin_action(db, ctx, "Ambulance", "create", str(ambulance.id))
    await db.commit()
    await db.refresh(ambulance)
    return ambulance


async def _get_fleet_ambulance_or_404(db: AsyncSession, ctx: AdminContext, ambulance_id: UUID) -> Ambulance:
    query = _fleet_query(ctx).filter(Ambulance.id == ambulance_id)
    ambulance = (await db.execute(query)).scalars().first()
    if not ambulance:
        raise HTTPException(status_code=404, detail="Ambulance not found")
    return ambulance


@router.patch("/ambulances/{ambulance_id}", response_model=AmbulanceResponse)
async def update_ambulance(
    ambulance_id: UUID,
    payload: AmbulanceUpdate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    ambulance = await _get_fleet_ambulance_or_404(db, ctx, ambulance_id)

    update_data = payload.model_dump(exclude_unset=True)
    if "vehicle_type" in update_data and update_data["vehicle_type"] not in AMBULANCE_VEHICLE_TYPES:
        raise HTTPException(status_code=422, detail="Unknown vehicle type")
    for key, value in update_data.items():
        setattr(ambulance, key, value)

    await log_admin_action(db, ctx, "Ambulance", "update", str(ambulance.id))
    try:
        await db.commit()
    except IntegrityError:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="An ambulance with this registration number already exists for this clinic.",
        )
    await db.refresh(ambulance)
    return ambulance


@router.patch("/ambulances/{ambulance_id}/status", response_model=AmbulanceResponse)
async def update_ambulance_status(
    ambulance_id: UUID,
    payload: AmbulanceStatusUpdate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if payload.status not in AMBULANCE_STATUSES:
        raise HTTPException(status_code=422, detail="Unknown ambulance status")
    ambulance = await _get_fleet_ambulance_or_404(db, ctx, ambulance_id)
    if ambulance.status == "on_trip" and payload.status != "available":
        raise HTTPException(status_code=409, detail="Ambulance is on an active trip.")

    ambulance.status = payload.status
    await log_admin_action(db, ctx, "Ambulance", "status_change", str(ambulance.id))
    await db.commit()
    await db.refresh(ambulance)
    return ambulance


@router.post("/ambulances/{ambulance_id}/assign-driver", response_model=AmbulanceResponse)
async def assign_driver(
    ambulance_id: UUID,
    payload: AmbulanceDriverAssign,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    ambulance = await _get_fleet_ambulance_or_404(db, ctx, ambulance_id)
    ambulance.driver_id = payload.driver_id
    ambulance.driver_name = payload.driver_name
    ambulance.driver_phone = payload.driver_phone

    await log_admin_action(db, ctx, "Ambulance", "assign_driver", str(ambulance.id))
    await db.commit()
    await db.refresh(ambulance)
    return ambulance


@router.get("/ambulance-requests", response_model=PaginatedResponse[AmbulanceRequestResponse])
async def list_ambulance_requests(
    status_filter: str | None = None,
    request_type: str | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    """Dispatch-console read model across the admin's clinic."""
    query = select(AmbulanceRequest).filter(AmbulanceRequest.clinic_id == ctx.staff.clinic_id)
    if status_filter:
        query = query.filter(AmbulanceRequest.status == status_filter)
    if request_type:
        query = query.filter(AmbulanceRequest.request_type == request_type)
    query = query.order_by(AmbulanceRequest.requested_at.desc())

    total = (await db.execute(select(func.count()).select_from(query.subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)
