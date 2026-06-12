"""Reusable FastAPI dependencies for backend-enforced role & permission checks.

Usage
-----
    from ..permissions import require_permission, require_role

    @router.post("/", dependencies=[Depends(require_permission("can_manage_billing"))])
    def create_invoice(...):
        ...
"""
from __future__ import annotations

from typing import Callable

from fastapi import Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession

from .database import get_db
from .models import ClinicStaff
from .security import get_current_staff_user


def require_permission(permission_name: str) -> Callable:
    """Return a FastAPI dependency that enforces a single permission flag.

    Doctors automatically pass all permission checks (implicit superuser).
    """

    def _checker(
        current_user: ClinicStaff = Depends(get_current_staff_user),
    ) -> ClinicStaff:
        if current_user.role == "Doctor":
            return current_user

        perms = current_user.permissions or {}
        if not bool(perms.get(permission_name, False)):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Missing required permission: {permission_name}",
            )
        return current_user

    return _checker


def require_role(role_name: str) -> Callable:
    """Return a FastAPI dependency that enforces a specific role."""

    def _checker(
        current_user: ClinicStaff = Depends(get_current_staff_user),
    ) -> ClinicStaff:
        if current_user.role != role_name:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"This action requires role: {role_name}",
            )
        return current_user

    return _checker


def require_any_role(*role_names: str) -> Callable:
    """Return a FastAPI dependency that passes if the user has any of the given roles."""

    def _checker(
        current_user: ClinicStaff = Depends(get_current_staff_user),
    ) -> ClinicStaff:
        if current_user.role not in role_names:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"This action requires one of roles: {', '.join(role_names)}",
            )
        return current_user

    return _checker


def get_current_user_for_audit(
    current_user: ClinicStaff = Depends(get_current_staff_user),
) -> ClinicStaff:
    """Passthrough dependency used to attach user context for audit logging."""
    return current_user


def require_admin_or_branch_admin() -> Callable:
    """Return a FastAPI dependency that checks if the user is an Owner, Admin, or Branch Admin."""

    def _checker(
        current_user: ClinicStaff = Depends(get_current_staff_user),
    ) -> ClinicStaff:
        if current_user.role in ("Owner", "Admin"):
            return current_user

        perms = current_user.permissions or {}
        if not bool(perms.get("can_manage_branch_admin", False)):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="This action requires Owner/Admin role or can_manage_branch_admin permission",
            )
        return current_user

    return _checker

