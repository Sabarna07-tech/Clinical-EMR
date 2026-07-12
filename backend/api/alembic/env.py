import asyncio
import os
import sys
from logging.config import fileConfig

from sqlalchemy import pool
from sqlalchemy.engine import Connection
from sqlalchemy.ext.asyncio import async_engine_from_config

from alembic import context

# this is the Alembic Config object, which provides
# access to the values within the .ini file in use.
config = context.config

# Interpret the config file for Python logging.
# This line sets up loggers basically.
if config.config_file_name is not None:
    fileConfig(config.config_file_name)

# add your model's MetaData object here
# for 'autogenerate' support
sys.path.append(os.path.abspath(os.path.join(os.path.dirname(__file__), '..')))
# Migrations (DDL) run over the *direct* connection (Supabase 5432), never the
# transaction pooler — the pooler can't run DDL reliably and drops prepared
# statements. DIRECT_DATABASE_URL falls back to DATABASE_URL so dev is unaffected.
from src.database import DIRECT_DATABASE_URL, Base, ssl_connect_args  # noqa: E402  (also coerces URL to async driver)
import src.models  # noqa: E402,F401
import src.hospital_models  # noqa: E402,F401  (hospital/admin models)
import src.ambulance_models  # noqa: E402,F401  (ambulance service models)
import src.queue_models  # noqa: E402,F401  (OPD queue/token models)
import src.pharmacy_models  # noqa: E402,F401  (pharmacy inventory/dispensing models)
import src.lab_models  # noqa: E402,F401  (lab catalog and ordering models)
import src.abdm_models  # noqa: E402,F401  (ABDM care-context models)

target_metadata = Base.metadata

config.set_main_option("sqlalchemy.url", DIRECT_DATABASE_URL)


def run_migrations_offline() -> None:
    """Run migrations in 'offline' mode.

    This configures the context with just a URL
    and not an Engine, though an Engine is acceptable
    here as well.  By skipping the Engine creation
    we don't even need a DBAPI to be available.

    Calls to context.execute() here emit the given string to the
    script output.

    """
    url = config.get_main_option("sqlalchemy.url")
    context.configure(
        url=url,
        target_metadata=target_metadata,
        literal_binds=True,
        dialect_opts={"paramstyle": "named"},
    )

    with context.begin_transaction():
        context.run_migrations()


def do_run_migrations(connection: Connection) -> None:
    context.configure(connection=connection, target_metadata=target_metadata)

    with context.begin_transaction():
        context.run_migrations()


async def run_async_migrations() -> None:
    """Create an async Engine and run migrations through a sync bridge."""
    connectable = async_engine_from_config(
        config.get_section(config.config_ini_section, {}),
        prefix="sqlalchemy.",
        poolclass=pool.NullPool,
        # SSL for Postgres (required by Supabase); empty for SQLite. No pooler
        # statement-cache tweaks — the direct connection supports prepared statements.
        connect_args=ssl_connect_args(DIRECT_DATABASE_URL, os.environ),
    )

    async with connectable.connect() as connection:
        await connection.run_sync(do_run_migrations)

    await connectable.dispose()


def run_migrations_online() -> None:
    """Run migrations in 'online' mode."""
    asyncio.run(run_async_migrations())


if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
