from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession
from uuid import UUID

from ...database import get_db
from ...hospital_models import ServiceCatalog, TariffPlan
from ...hospital_schemas import (
    ServiceCatalogResponse, ServiceCatalogCreate,
    TariffPlanResponse, TariffPlanCreate,
    PaginatedResponse
)
from ...admin_context import AdminContext, get_admin_context, log_admin_action, PaginationParams
from sqlalchemy import select, func

router = APIRouter(prefix="/master-data", tags=["Admin: Master Data"])


# --- Services ---
@router.get("/services", response_model=PaginatedResponse[ServiceCatalogResponse])
async def get_services(
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(ServiceCatalog).filter(ServiceCatalog.org_id == ctx.org_id)
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)

@router.post("/services", response_model=ServiceCatalogResponse, status_code=status.HTTP_201_CREATED)
async def create_service(
    payload: ServiceCatalogCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin:
        raise HTTPException(status_code=403, detail="Only Owners/Admins can create master services.")
    service = ServiceCatalog(**payload.model_dump())
    db.add(service)
    await db.flush()
    await log_admin_action(db, ctx, "ServiceCatalog", "create", str(service.id))
    await db.commit()
    await db.refresh(service)
    return service

@router.patch("/services/{service_id}", response_model=ServiceCatalogResponse)
async def update_service(
    service_id: UUID,
    payload: ServiceCatalogCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin:
        raise HTTPException(status_code=403, detail="Only Owners/Admins can edit master services.")
    service = (await db.execute(select(ServiceCatalog).filter(ServiceCatalog.id == service_id, ServiceCatalog.org_id == ctx.org_id))).scalars().first()
    if not service:
        raise HTTPException(status_code=404, detail="Service not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(service, key, value)
    await log_admin_action(db, ctx, "ServiceCatalog", "update", str(service.id))
    await db.commit()
    await db.refresh(service)
    return service


# --- Tariffs ---
@router.get("/tariffs", response_model=PaginatedResponse[TariffPlanResponse])
async def get_tariffs(
    branch_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(TariffPlan).filter(TariffPlan.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(TariffPlan.branch_id == ctx.branch_id)
    elif branch_id:
        query = query.filter(TariffPlan.branch_id == branch_id)
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)

@router.post("/tariffs", response_model=TariffPlanResponse, status_code=status.HTTP_201_CREATED)
async def create_tariff(
    payload: TariffPlanCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin and payload.branch_id != ctx.branch_id:
        raise HTTPException(status_code=403, detail="Cannot create tariff for another branch.")
    tariff = TariffPlan(**payload.model_dump())
    db.add(tariff)
    await db.flush()
    await log_admin_action(db, ctx, "TariffPlan", "create", str(tariff.id))
    await db.commit()
    await db.refresh(tariff)
    return tariff

@router.patch("/tariffs/{tariff_id}", response_model=TariffPlanResponse)
async def update_tariff(
    tariff_id: UUID,
    payload: TariffPlanCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(TariffPlan).filter(TariffPlan.id == tariff_id, TariffPlan.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(TariffPlan.branch_id == ctx.branch_id)
    tariff = (await db.execute(query)).scalars().first()
    if not tariff:
        raise HTTPException(status_code=404, detail="Tariff not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(tariff, key, value)
    await log_admin_action(db, ctx, "TariffPlan", "update", str(tariff.id))
    await db.commit()
    await db.refresh(tariff)
    return tariff
