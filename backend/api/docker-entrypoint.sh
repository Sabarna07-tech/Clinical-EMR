#!/bin/sh
# Container entrypoint for the PulseDesk API.
#
# Default (no args): run the web server.
# `release` / `migrate` arg: apply DB migrations as a gated deploy step.
#
# Migrations are intentionally NOT run on server boot: with more than one
# instance that races the schema, and the runbook wants `alembic upgrade head`
# as a separate, gated release step. Run it once per deploy, before traffic
# shifts, e.g.:
#     docker compose run --rm api release
#     # or on a PaaS, set this as the "release command"
set -e

case "$1" in
  release|migrate)
    echo "Running Alembic migrations (alembic upgrade head)..."
    exec alembic upgrade head
    ;;
esac

# Default: serve the API.
# WEB_CONCURRENCY sets the uvicorn worker count. It defaults to 1 because the
# live-tracking WebSocket rooms and the slowapi rate limiter both hold state in
# process memory — safe only single-worker until Phase 2/5 move that to Redis.
WORKERS="${WEB_CONCURRENCY:-1}"
echo "Starting Uvicorn (${WORKERS} worker(s)) on :8000..."
exec uvicorn src.main:app --host 0.0.0.0 --port 8000 --workers "${WORKERS}"
