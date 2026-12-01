"""Shared database connection helper (psycopg 3)."""
import os

import psycopg

DEFAULT_URL = "postgresql://fitness:fitness@localhost:5432/fitness_tracker"


def get_connection() -> psycopg.Connection:
    """Connect using DATABASE_URL if set, otherwise the docker-compose defaults."""
    return psycopg.connect(os.environ.get("DATABASE_URL", DEFAULT_URL))
