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
from collections.abc import Mapping
from contextlib import asynccontextmanager
from http import HTTPStatus
import logging
import os
import time
from pathlib import Path

from fastapi import FastAPI, Request, Depends, Response
from fastapi.middleware.cors import CORSMiddleware
from slowapi.errors import RateLimitExceeded
from slowapi import _rate_limit_exceeded_handler
from slowapi.middleware import SlowAPIMiddleware
from asgi_correlation_id import CorrelationIdMiddleware
import sentry_sdk
from pythonjsonlogger import jsonlogger
from sqlalchemy.ext.asyncio import AsyncSession

from .security import limiter
from .database import Base, engine, get_db, ssl_disabled
from .routers import auth, patients, visits, appointments, prescriptions, reports, billing, ai, medicines
from .routers import doctors
from .routers import vitals, records, reminders, notifications
from .routers import staff
from .routers import clinical_safety, audit_log, diagnoses
from .routers import telehealth
from .routers import ambulance
from .routers import queue
from .routers import pharmacy, lab
from .routers import abdm
from .routers import admin as admin_routers


def validate_production_config(env: Mapping[str, str]) -> None:
    """Fail fast at startup when production config is missing or unsafe.

    ``JWT_SECRET`` is already enforced in ``security.py`` at import time. In
    production we additionally require an explicit ``DATABASE_URL`` and CORS
    allowlist (never the SQLite dev DB / dev origins), object-storage credentials
    when object storage is on, and a **real** SMS provider — the mock sender only
    logs, so shipping it would silently break OTP login. WhatsApp is opt-in
    (``WHATSAPP_ENABLED``); when enabled in production it likewise needs a
    real provider + credentials, but is required to configure nothing when
    left off. We also refuse to run against a Postgres DB with SSL explicitly
    disabled. Dev defaults are untouched.
    """
    if env.get("ENV") != "production":
        return

    problems: list[str] = []
    missing = [name for name in ("DATABASE_URL", "CORS_ORIGINS") if not env.get(name)]
    if env.get("ABDM_ENABLED", "false").strip().lower() in ("1", "true", "yes"):
        missing += [name for name in ("ABDM_CLIENT_ID", "ABDM_CLIENT_SECRET", "ABDM_HFR_ID", "ABDM_HPR_ID") if not env.get(name)]
        if env.get("ABDM_ENV") not in ("sandbox", "prod"):
            problems.append("ABDM_ENV must be 'sandbox' or 'prod' when ABDM_ENABLED=true")

    # Object storage (STORAGE_BACKEND != local) needs its bucket + credentials;
    # local dev needs none of these.
    if env.get("STORAGE_BACKEND", "local").lower() != "local":
        missing += [
            name
            for name in ("STORAGE_BUCKET", "SUPABASE_URL", "SUPABASE_KEY")
            if not env.get(name)
        ]

    # OTP delivery must use a real SMS provider in production.
    sms_provider = env.get("SMS_PROVIDER", "mock").lower()
    sms_required = {
        "msg91": ("MSG91_AUTH_KEY", "MSG91_SENDER_ID", "MSG91_TEMPLATE_ID"),
        "twilio": ("TWILIO_ACCOUNT_SID", "TWILIO_AUTH_TOKEN", "TWILIO_FROM"),
    }
    if sms_provider == "mock":
        problems.append(
            "SMS_PROVIDER must be a real provider (e.g. 'msg91') in production; "
            "the mock sender does not deliver OTPs"
        )
    elif sms_provider in sms_required:
        missing += [name for name in sms_required[sms_provider] if not env.get(name)]
    else:
        problems.append(
            f"Unknown SMS_PROVIDER '{sms_provider}' (expected 'msg91' or 'twilio')"
        )

    # WhatsApp is opt-in (WHATSAPP_ENABLED); when it's on in production it
    # needs a real provider + credentials — same shape as the SMS check above.
    if env.get("WHATSAPP_ENABLED", "false").strip().lower() in ("1", "true", "yes"):
        whatsapp_provider = env.get("WHATSAPP_PROVIDER", "mock").lower()
        whatsapp_required = {
            "cloud": ("WHATSAPP_TOKEN", "WHATSAPP_PHONE_ID"),
        }
        if whatsapp_provider == "mock":
            problems.append(
                "WHATSAPP_ENABLED is true but WHATSAPP_PROVIDER is 'mock' in "
                "production; the mock sender does not deliver WhatsApp messages"
            )
        elif whatsapp_provider in whatsapp_required:
            missing += [
                name for name in whatsapp_required[whatsapp_provider] if not env.get(name)
            ]
        else:
            problems.append(
                f"Unknown WHATSAPP_PROVIDER '{whatsapp_provider}' (expected 'cloud')"
            )

    # DB SSL footgun: refuse to run prod against Postgres with TLS explicitly off.
    db_url = env.get("DATABASE_URL", "")
    if db_url.startswith("postgres") and ssl_disabled(env.get("DB_SSL")):
        problems.append(
            "DB_SSL is explicitly disabled but ENV=production with a Postgres "
            "DATABASE_URL — database SSL must be enabled"
        )

    if missing:
        problems.append(
            "Missing required production environment variable(s): " + ", ".join(missing)
        )
    if problems:
        raise RuntimeError(
            "; ".join(problems)
            + " (ENV=production). Set values in the platform secret store — see "
            "docs/CLOUD_MIGRATION_RUNBOOK.md."
        )


# .env is already loaded (via the database import above); enforce prod config now.
validate_production_config(os.environ)


logger = logging.getLogger()
logger.setLevel(logging.INFO)
if not logger.handlers:
    logHandler = logging.StreamHandler()
else:
    logHandler = logger.handlers[0]
formatter = jsonlogger.JsonFormatter('%(asctime)s %(levelname)s %(name)s %(correlation_id)s %(message)s')
logHandler.setFormatter(formatter)
if not logger.handlers:
    logger.addHandler(logHandler)

# Initialize Sentry if DSN is provided
SENTRY_DSN = os.getenv("SENTRY_DSN")
if SENTRY_DSN:
    sentry_sdk.init(
        dsn=SENTRY_DSN,
        traces_sample_rate=1.0,
    )

# Ensure upload directories exist
UPLOAD_BASE = Path(__file__).resolve().parents[1] / "uploads"
(UPLOAD_BASE / "reports").mkdir(parents=True, exist_ok=True)


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Base.metadata.create_all(bind=engine) -> removed, use alembic migrations
    yield


app = FastAPI(
    title="Clinical EMR API",
    description="PulseDesk — Lightweight EMR Backend",
    version="0.3.0",
    lifespan=lifespan,
)

app.state.limiter = limiter
app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)
app.add_middleware(SlowAPIMiddleware)

# Explicit allowlist — `*` with credentials is invalid (browsers reject it) and
# insecure. Origins come from CORS_ORIGINS (comma-separated); default to local dev.
cors_origins = [
    o.strip()
    for o in os.getenv("CORS_ORIGINS", "http://localhost:8000,http://127.0.0.1:8000").split(",")
    if o.strip()
]

app.add_middleware(CorrelationIdMiddleware)
app.add_middleware(
    CORSMiddleware,
    allow_origins=cors_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*", "X-Request-ID"],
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
app.include_router(auth.router,             prefix="/v1/auth",            tags=["auth"])
app.include_router(doctors.router,          prefix="/v1/doctors",         tags=["doctors"])
app.include_router(patients.router,         prefix="/v1/patients",        tags=["patients"])
app.include_router(vitals.router,           prefix="/v1/vitals",          tags=["vitals"])
app.include_router(records.router,          prefix="/v1/records",         tags=["records"])
app.include_router(reminders.router,        prefix="/v1/reminders",       tags=["reminders"])
app.include_router(staff.router,            prefix="/v1/staff",           tags=["staff"])
app.include_router(visits.router,           prefix="/v1",                tags=["visits"])
app.include_router(appointments.router,     prefix="/v1/appointments",    tags=["appointments"])
app.include_router(prescriptions.router,    prefix="/v1/prescriptions",   tags=["prescriptions"])
app.include_router(reports.router,          prefix="/v1/reports",         tags=["reports"])
app.include_router(notifications.router,    prefix="/v1/notifications",   tags=["notifications"])
app.include_router(billing.router,          prefix="/v1/invoices",        tags=["billing"])
app.include_router(ai.router,              prefix="/v1/ai",              tags=["ai"])
app.include_router(medicines.router,        prefix="/v1/medicines",       tags=["medicines"])
app.include_router(diagnoses.router,        prefix="/v1/diagnoses",       tags=["diagnoses"])
app.include_router(clinical_safety.router,  prefix="/v1/safety",          tags=["clinical-safety"])
app.include_router(audit_log.router,        prefix="/v1/audit-logs",      tags=["audit"])
app.include_router(telehealth.router,       prefix="/v1/teleconsult",     tags=["telehealth"])
app.include_router(ambulance.router,        prefix="/v1/ambulance",       tags=["ambulance"])
app.include_router(queue.router,            prefix="/v1/queue",           tags=["queue"])
app.include_router(pharmacy.router,         prefix="/v1/pharmacy",        tags=["pharmacy"])
app.include_router(lab.router,              prefix="/v1/lab",             tags=["lab"])
app.include_router(abdm.router,             prefix="/v1/abdm",            tags=["abdm"])

# Admin Routers
app.include_router(admin_routers.orgs_router,         prefix="/v1/admin")
app.include_router(admin_routers.branches_router,     prefix="/v1/admin")
app.include_router(admin_routers.departments_router,  prefix="/v1/admin")
app.include_router(admin_routers.facilities_router,   prefix="/v1/admin")
app.include_router(admin_routers.staff_router,        prefix="/v1/admin")
app.include_router(admin_routers.master_data_router,  prefix="/v1/admin")
app.include_router(admin_routers.compliance_router,   prefix="/v1/admin")
app.include_router(admin_routers.ambulances_router,   prefix="/v1/admin")


@app.get("/health", tags=["infra"])
async def health_check():
    return {"status": "ok", "service": "clinic-emr-api", "version": "0.3.0"}

@app.get("/ready", tags=["infra"])
async def readiness_check(response: Response, db: AsyncSession = Depends(get_db)):
    """Readiness probe — pings the DB. Returns 503 when it is unreachable so a
    load balancer / Fly health check actually gates traffic on DB reachability
    (the error detail is logged, not returned, to avoid leaking the DB host)."""
    try:
        from sqlalchemy import text
        await db.execute(text("SELECT 1"))
        return {"status": "ready"}
    except Exception as e:
        logger.error("Readiness check failed: %s", e)
        response.status_code = HTTPStatus.SERVICE_UNAVAILABLE
        return {"status": "not_ready"}
