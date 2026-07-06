# Production image for the PulseDesk API.
# - Pinned slim base, no build toolchain left in the final image.
# - Dependencies installed in their own cached layer.
# - Runs as a non-root user; no secrets baked in (all config via runtime env).
# - Migrations run as a gated `release` step, never on app boot
#   (see docker-entrypoint.sh).
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1

WORKDIR /app

# 1) Dependencies — cached until requirements.txt changes.
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 2) Application code + migrations. Only what the runtime / release step needs;
#    dev scratch (patch_*.py, *.db, .env, tests) is excluded via .dockerignore.
COPY src/ ./src/
COPY alembic/ ./alembic/
COPY alembic.ini ./
COPY docker-entrypoint.sh ./

# 3) Non-root user owning the app tree.
RUN chmod +x docker-entrypoint.sh \
    && useradd --create-home --uid 10001 appuser \
    && chown -R appuser:appuser /app
USER appuser

# No secrets in the image — GEMINI_API_KEY and all other config come from env.
ENV GEMINI_API_KEY=""

EXPOSE 8000

# Default command serves the API; pass `release` to run migrations instead.
ENTRYPOINT ["/app/docker-entrypoint.sh"]
