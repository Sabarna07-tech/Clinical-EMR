"""
Clinical EMR — FastAPI Backend
================================
Run locally:
    pip install -r requirements.txt
    python -m src.seed          # populate the DB with sample data
    uvicorn src.main:app --reload --port 8000

Swagger UI: http://localhost:8000/docs
OpenAPI spec: http://localhost:8000/openapi.json
"""
from contextlib import asynccontextmanager
from http import HTTPStatus
import logging
import time

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware

from .database import Base, engine
from .routers import auth, patients, visits, appointments, prescriptions, reports, billing, ai, medicines
from .routers import doctors
from .routers import vitals, records, reminders
from .routers import staff


logging.basicConfig(level=logging.INFO, format="[%(levelname)s] %(message)s")
logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Create all SQLAlchemy tables on startup (no-op if they already exist).
    Base.metadata.create_all(bind=engine)
    yield
    # Shutdown: nothing to clean up for SQLite; add pool.dispose() for PG.


app = FastAPI(
    title="Clinical EMR API",
    description="PulseDesk — Lightweight EMR Backend",
    version="0.2.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Tighten in production
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def log_requests(request: Request, call_next):
    start = time.perf_counter()
    try:
        response = await call_next(request)
    except Exception:
        duration_ms = int((time.perf_counter() - start) * 1000)
        logger.exception(
            "%s %s - 500 INTERNAL SERVER ERROR - %dms",
            request.method,
            request.url.path,
            duration_ms,
        )
        raise

    duration_ms = int((time.perf_counter() - start) * 1000)
    status_text = (
        HTTPStatus(response.status_code).phrase
        if response.status_code in HTTPStatus._value2member_map_
        else ""
    )
    logger.info(
        "%s %s - %d %s - %dms",
        request.method,
        request.url.path,
        response.status_code,
        status_text,
        duration_ms,
    )
    return response

# Routers
app.include_router(auth.router,          prefix="/v1/auth",         tags=["auth"])
app.include_router(doctors.router,       prefix="/v1/doctors",      tags=["doctors"])
app.include_router(patients.router,      prefix="/v1/patients",     tags=["patients"])
app.include_router(vitals.router,        prefix="/v1/vitals",       tags=["vitals"])
app.include_router(records.router,       prefix="/v1/records",      tags=["records"])
app.include_router(reminders.router,     prefix="/v1/reminders",    tags=["reminders"])
app.include_router(staff.router,         prefix="/v1/staff",        tags=["staff"])
app.include_router(visits.router,        prefix="/v1",             tags=["visits"])
app.include_router(appointments.router,  prefix="/v1/appointments", tags=["appointments"])
app.include_router(prescriptions.router, prefix="/v1/prescriptions",tags=["prescriptions"])
app.include_router(reports.router,       prefix="/v1/reports",      tags=["reports"])
app.include_router(billing.router,       prefix="/v1/invoices",     tags=["billing"])
app.include_router(ai.router,            prefix="/v1/ai",           tags=["ai"])
app.include_router(medicines.router,     prefix="/v1/medicines",    tags=["medicines"])


@app.get("/health", tags=["infra"])
async def health():
    return {"status": "ok", "service": "clinic-emr-api", "version": "0.2.0"}
