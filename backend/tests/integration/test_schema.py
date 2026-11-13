"""The ORM models, wherever they live, must match the migrations exactly."""

from alembic.autogenerate import compare_metadata
from alembic.migration import MigrationContext
from sqlalchemy.orm import configure_mappers

from app.orm import Base
from app.shared.infrastructure.db import engine


def _include(obj, name, type_, reflected, compare_to):
    # Same filter as migrations/env.py: PostGIS objects exist only in the database.
    return not (reflected and compare_to is None)


def test_models_match_migrations():
    with engine.connect() as connection:
        context = MigrationContext.configure(connection, opts={"include_object": _include})
        assert compare_metadata(context, Base.metadata) == []


def test_relationships_resolve():
    configure_mappers()
