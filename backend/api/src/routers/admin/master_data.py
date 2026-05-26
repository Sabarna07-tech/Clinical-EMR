from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from uuid import UUID

from ...database import get_db
from ...hospital_models import ServiceCatalog, TariffPlan
from ...hospital_schemas import (
    ServiceCatalogResponse, ServiceCatalogCreate,
    TariffPlanResponse, TariffPlanCreate,
    PaginatedResponse
)
from ...admin_context import AdminContext, get_admin_context, log_admin_action, PaginationParams

router = APIRouter(prefix="/master-data", tags=["Admin: Master Data"])


# --- Services ---
@router.get("/services", response_model=PaginatedResponse[ServiceCatalogResponse])
def get_services(
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: Session = Depends(get_db),
):
    query = db.query(ServiceCatalog).filter(ServiceCatalog.org_id == ctx.org_id)
    total = query.count()
    items = query.offset(pagination.offset).limit(pagination.size).all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)

@router.post("/services", response_model=ServiceCatalogResponse, status_code=status.HTTP_201_CREATED)
def create_service(
    payload: ServiceCatalogCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: Session = Depends(get_db),
):
    if not ctx.is_super_admin:
        raise HTTPException(status_code=403, detail="Only Owners/Admins can create master services.")
    service = ServiceCatalog(**payload.model_dump())
    db.add(service)
    db.flush()
    log_admin_action(db, ctx, "ServiceCatalog", "create", str(service.id))
    db.commit()
    db.refresh(service)
    return service

@router.patch("/services/{service_id}", response_model=ServiceCatalogResponse)
def update_service(
    service_id: UUID,
    payload: ServiceCatalogCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: Session = Depends(get_db),
):
    if not ctx.is_super_admin:
        raise HTTPException(status_code=403, detail="Only Owners/Admins can edit master services.")
    service = db.query(ServiceCatalog).filter(ServiceCatalog.id == service_id, ServiceCatalog.org_id == ctx.org_id).first()
    if not service:
        raise HTTPException(status_code=404, detail="Service not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(service, key, value)
    log_admin_action(db, ctx, "ServiceCatalog", "update", str(service.id))
    db.commit()
    db.refresh(service)
    return service


# --- Tariffs ---
@router.get("/tariffs", response_model=PaginatedResponse[TariffPlanResponse])
def get_tariffs(
    branch_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: Session = Depends(get_db),
):
    query = db.query(TariffPlan).filter(TariffPlan.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(TariffPlan.branch_id == ctx.branch_id)
    elif branch_id:
        query = query.filter(TariffPlan.branch_id == branch_id)
    total = query.count()
    items = query.offset(pagination.offset).limit(pagination.size).all()
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)

@router.post("/tariffs", response_model=TariffPlanResponse, status_code=status.HTTP_201_CREATED)
def create_tariff(
    payload: TariffPlanCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: Session = Depends(get_db),
):
    if not ctx.is_super_admin and payload.branch_id != ctx.branch_id:
        raise HTTPException(status_code=403, detail="Cannot create tariff for another branch.")
    tariff = TariffPlan(**payload.model_dump())
    db.add(tariff)
    db.flush()
    log_admin_action(db, ctx, "TariffPlan", "create", str(tariff.id))
    db.commit()
    db.refresh(tariff)
    return tariff

@router.patch("/tariffs/{tariff_id}", response_model=TariffPlanResponse)
def update_tariff(
    tariff_id: UUID,
    payload: TariffPlanCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: Session = Depends(get_db),
):
    query = db.query(TariffPlan).filter(TariffPlan.id == tariff_id, TariffPlan.org_id == ctx.org_id)
    if not ctx.is_super_admin:
        query = query.filter(TariffPlan.branch_id == ctx.branch_id)
    tariff = query.first()
    if not tariff:
        raise HTTPException(status_code=404, detail="Tariff not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(tariff, key, value)
    log_admin_action(db, ctx, "TariffPlan", "update", str(tariff.id))
    db.commit()
    db.refresh(tariff)
    return tariff
