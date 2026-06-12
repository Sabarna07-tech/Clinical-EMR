"""Medicine Master search router — lightning-fast typeahead over 254k Indian medicines."""
from __future__ import annotations

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import MedicineMaster
from ..schemas import MedicineResponse
from ..security import get_current_user_token
from sqlalchemy import select

router = APIRouter()


@router.get("/search", response_model=list[MedicineResponse])
async def search_medicines(
    q: str = Query(..., min_length=2, description="Brand name or salt composition to search"),
    db: AsyncSession = Depends(get_db),
    token: dict = Depends(get_current_user_token),
) -> list[MedicineMaster]:
    """Typeahead search through the 254k Indian medicine master records.

    - Filters out discontinued medicines.
    - Matches brand ``name`` OR ``short_composition1`` (ILIKE, case-insensitive).
    - Returns at most 20 results for low-latency UI response.
    """
    pattern = f"%{q}%"
    results: list[MedicineMaster] = (
        (await db.execute(select(MedicineMaster)
        .filter(
            MedicineMaster.Is_discontinued == False,  # noqa: E712
            (
                MedicineMaster.name.ilike(pattern)
                | MedicineMaster.short_composition1.ilike(pattern)
            ),
        )
        .limit(20))).scalars().all()
    )
    return results
