from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession
from uuid import UUID

from ...database import get_db
from ...hospital_models import Room, Counter
from ...hospital_schemas import (
    RoomResponse, RoomCreate, 
    CounterResponse, CounterCreate, 
    PaginatedResponse
)
from ...admin_context import AdminContext, get_admin_context, log_admin_action, PaginationParams
from sqlalchemy import select, func

router = APIRouter(prefix="", tags=["Admin: Facilities"])


# --- Rooms ---

@router.get("/rooms", response_model=PaginatedResponse[RoomResponse])
async def get_rooms(
    branch_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(Room).filter(Room.branch_id == branch_id if branch_id else Room.branch_id == ctx.branch_id)
    if not ctx.is_super_admin:
        query = query.filter(Room.branch_id == ctx.branch_id)
        
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)


@router.post("/rooms", response_model=RoomResponse, status_code=status.HTTP_201_CREATED)
async def create_room(
    payload: RoomCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin and payload.branch_id != ctx.branch_id:
        raise HTTPException(status_code=403, detail="Cannot create room in another branch.")
        
    room = Room(**payload.model_dump())
    db.add(room)
    await db.flush()
    
    await log_admin_action(db, ctx, "Room", "create", str(room.id))
    await db.commit()
    await db.refresh(room)
    return room


@router.patch("/rooms/{room_id}", response_model=RoomResponse)
async def update_room(
    room_id: UUID,
    payload: RoomCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(Room).filter(Room.id == room_id)
    if not ctx.is_super_admin:
        query = query.filter(Room.branch_id == ctx.branch_id)
        
    room = (await db.execute(query)).scalars().first()
    if not room:
        raise HTTPException(status_code=404, detail="Room not found")
        
    update_data = payload.model_dump(exclude_unset=True)
    for key, value in update_data.items():
        setattr(room, key, value)
        
    await log_admin_action(db, ctx, "Room", "update", str(room.id))
    await db.commit()
    await db.refresh(room)
    return room


# --- Counters ---

@router.get("/counters", response_model=PaginatedResponse[CounterResponse])
async def get_counters(
    branch_id: UUID | None = None,
    pagination: PaginationParams = Depends(),
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(Counter).filter(Counter.branch_id == branch_id if branch_id else Counter.branch_id == ctx.branch_id)
    if not ctx.is_super_admin:
        query = query.filter(Counter.branch_id == ctx.branch_id)
        
    total = (await db.execute(select(func.count()).select_from((query).subquery()))).scalar()
    items = (await db.execute(query.offset(pagination.offset).limit(pagination.size))).scalars().all()
    
    return PaginatedResponse(items=items, total=total, page=pagination.page, size=pagination.size)


@router.post("/counters", response_model=CounterResponse, status_code=status.HTTP_201_CREATED)
async def create_counter(
    payload: CounterCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    if not ctx.is_super_admin and payload.branch_id != ctx.branch_id:
        raise HTTPException(status_code=403, detail="Cannot create counter in another branch.")
        
    counter = Counter(**payload.model_dump())
    db.add(counter)
    await db.flush()
    
    await log_admin_action(db, ctx, "Counter", "create", str(counter.id))
    await db.commit()
    await db.refresh(counter)
    return counter


@router.patch("/counters/{counter_id}", response_model=CounterResponse)
async def update_counter(
    counter_id: UUID,
    payload: CounterCreate,
    ctx: AdminContext = Depends(get_admin_context),
    db: AsyncSession = Depends(get_db),
):
    query = select(Counter).filter(Counter.id == counter_id)
    if not ctx.is_super_admin:
        query = query.filter(Counter.branch_id == ctx.branch_id)
        
    counter = (await db.execute(query)).scalars().first()
    if not counter:
        raise HTTPException(status_code=404, detail="Counter not found")
        
    update_data = payload.model_dump(exclude_unset=True)
    for key, value in update_data.items():
        setattr(counter, key, value)
        
    await log_admin_action(db, ctx, "Counter", "update", str(counter.id))
    await db.commit()
    await db.refresh(counter)
    return counter
