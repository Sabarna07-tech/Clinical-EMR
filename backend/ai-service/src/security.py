"""JWT bearer authentication for the standalone AI service.

This service previously had no authentication at all — anyone who could reach
it could spend the configured Gemini quota. It reuses the same JWT_SECRET /
algorithm as the main API (``backend/api/src/security.py``) so an access token
already issued to a doctor_app session is accepted here too; this service does
not mint or refresh tokens of its own.

Required when ``ENV=production`` (fails fast at import if ``JWT_SECRET`` is
missing, mirroring the main API). Optional otherwise, so local dev/testing
against this service alone — without a running main API to mint a token —
stays easy. When a token *is* presented, it is always fully verified in every
environment: a bad token is never silently accepted.
"""
import os
import secrets

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

ALGORITHM = "HS256"

JWT_SECRET = os.environ.get("JWT_SECRET")
if not JWT_SECRET:
    if os.environ.get("ENV") == "production":
        raise RuntimeError("JWT_SECRET must be set in production for backend/ai-service")
    # Dev-only ephemeral secret (mirrors backend/api/src/security.py) so the
    # service still boots without configuration; tokens from the main API only
    # validate here if JWT_SECRET is explicitly shared between the two.
    JWT_SECRET = secrets.token_urlsafe(32)

_security = HTTPBearer(auto_error=False)


async def require_auth(
    credentials: HTTPAuthorizationCredentials | None = Depends(_security),
) -> dict | None:
    """FastAPI dependency guarding AI endpoints.

    - ``ENV=production``: a valid bearer token is mandatory.
    - Any other environment: optional — a missing token is allowed, but a
      *presented* token is still fully verified; an invalid one is rejected
      regardless of environment.
    """
    if credentials is None:
        if os.environ.get("ENV") == "production":
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Authentication required",
                headers={"WWW-Authenticate": "Bearer"},
            )
        return None

    try:
        return jwt.decode(credentials.credentials, JWT_SECRET, algorithms=[ALGORITHM])
    except jwt.ExpiredSignatureError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token has expired")
    except jwt.InvalidTokenError:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid token")
