"""Auth router — JWT token issuance stub."""
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel

router = APIRouter()


class TokenRequest(BaseModel):
    username: str
    password: str


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int = 3600


@router.post("/token", response_model=TokenResponse)
async def login(req: TokenRequest):
    # TODO: validate credentials against DB, issue real JWT
    # Placeholder: reject invalid credentials
    if req.username != "doctor" or req.password != "changeme":
        raise HTTPException(status_code=401, detail="Invalid credentials")
    return TokenResponse(access_token="stub-jwt-token-replace-in-production")
