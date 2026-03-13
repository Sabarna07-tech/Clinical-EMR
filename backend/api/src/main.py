"""
Clinical EMR — FastAPI Backend Skeleton
========================================
Run locally:
    pip install -r requirements.txt
    uvicorn src.main:app --reload --port 8000

Swagger UI: http://localhost:8000/docs
OpenAPI spec: http://localhost:8000/openapi.json
"""
from contextlib import asynccontextmanager
from fastapi import FastAPI, Depends, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from fastapi.middleware.cors import CORSMiddleware

from .routers import auth, patients, visits, appointments, prescriptions, reports, billing, ai


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Startup: initialise DB connection pool, load config, etc.
    # TODO: replace with real DB init (e.g., asyncpg pool, SQLAlchemy async)
    yield
    # Shutdown: close DB connections, flush logs, etc.


app = FastAPI(
    title="Clinical EMR API",
    description="PulseDesk — Lightweight EMR Backend",
    version="0.1.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Tighten in production
    allow_methods=["*"],
    allow_headers=["*"],
)

# Routers
app.include_router(auth.router, prefix="/v1/auth", tags=["auth"])
app.include_router(patients.router, prefix="/v1/patients", tags=["patients"])
app.include_router(visits.router, prefix="/v1/visits", tags=["visits"])
app.include_router(appointments.router, prefix="/v1/appointments", tags=["appointments"])
app.include_router(prescriptions.router, prefix="/v1/prescriptions", tags=["prescriptions"])
app.include_router(reports.router, prefix="/v1/reports", tags=["reports"])
app.include_router(billing.router, prefix="/v1/invoices", tags=["billing"])
app.include_router(ai.router, prefix="/v1/ai", tags=["ai"])


@app.get("/health", tags=["infra"])
async def health():
    return {"status": "ok", "service": "clinic-emr-api", "version": "0.1.0"}
