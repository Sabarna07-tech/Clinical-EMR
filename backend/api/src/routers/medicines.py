"""Medicine Master search router — lightning-fast typeahead over 254k Indian medicines.

Performance on Postgres: a pg_trgm GIN index on name/short_composition1/
short_composition2 backs the ILIKE filter below (see alembic revision
8d4f2c6b0e55, guarded to the postgresql dialect — SQLite dev is unaffected and
needs no index for its much smaller/local dev datasets).
"""
from __future__ import annotations

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import MedicineMaster
from ..schemas import MedicineResponse
from ..security import get_current_user_token
from sqlalchemy import case, select

router = APIRouter()


@router.get("/search", response_model=list[MedicineResponse])
async def search_medicines(
    q: str = Query(..., min_length=2, description="Brand name or salt composition to search"),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
) -> list[MedicineMaster]:
    """Typeahead search through the 254k Indian medicine master records.

    - Filters out discontinued medicines.
    - Matches brand ``name``, ``short_composition1``, or ``short_composition2``
      (ILIKE, case-insensitive).
    - Ranked: exact name match, then name-prefix, then name substring, then
      composition1 substring, then composition2 substring — so a brand-name
      hit always outranks an incidental salt-name hit.
    - Returns at most 20 results for low-latency UI response.
    """
    pattern = f"%{q}%"
    prefix_pattern = f"{q}%"

    rank = case(
        (MedicineMaster.name.ilike(q), 0),
        (MedicineMaster.name.ilike(prefix_pattern), 1),
        (MedicineMaster.name.ilike(pattern), 2),
        (MedicineMaster.short_composition1.ilike(pattern), 3),
        (MedicineMaster.short_composition2.ilike(pattern), 4),
        else_=5,
    )

    results: list[MedicineMaster] = (
        (await db.execute(select(MedicineMaster)
        .filter(
            MedicineMaster.Is_discontinued == False,  # noqa: E712
            (
                MedicineMaster.name.ilike(pattern)
                | MedicineMaster.short_composition1.ilike(pattern)
                | MedicineMaster.short_composition2.ilike(pattern)
            ),
        )
        .order_by(rank, MedicineMaster.name.asc())
        .limit(20))).scalars().all()
    )
    return results
