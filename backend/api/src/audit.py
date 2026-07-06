"""Server-side audit trail utility.

Every state-changing operation should call ``await log_audit()`` to record
who performed the action, on which entity, and with what details.
"""
from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any

from sqlalchemy.ext.asyncio import AsyncSession


async def log_audit(
    db: AsyncSession,
    *,
    staff_id: uuid.UUID,
    clinic_id: uuid.UUID,
    action: str,
    entity_type: str,
    entity_id: uuid.UUID | str | None = None,
    details: dict[str, Any] | None = None,
) -> None:
    """Write a single audit-log row.

    Declared ``async`` so callers can uniformly ``await log_audit(...)`` (the
    convention used across every router). The 19 existing ``await log_audit``
    call sites require this; previously the function was a plain ``def`` and
    awaiting its ``None`` return would have raised ``TypeError`` on any code
    path that reached it.

    Import the model lazily to avoid circular-import issues at module level.
    """
    from .models import AuditLog  # deferred import

    entry = AuditLog(
        clinic_id=clinic_id,
        staff_id=staff_id,
        action=action,
        entity_type=entity_type,
        entity_id=str(entity_id) if entity_id else None,
        details=details or {},
    )
    db.add(entry)
    # Callers are expected to commit the session themselves (often
    # together with the primary business-logic objects).
