#!/bin/sh
set -e

# Run database migrations
echo "Running Alembic migrations..."
alembic upgrade head

# Start application
echo "Starting Uvicorn..."
exec uvicorn src.main:app --host 0.0.0.0 --port 8000
