"""Imports every area's tables so the shared metadata is complete.

Import this before the first query, and from migrations/env.py, so relationships that
name a table in another area resolve.
"""

from app.advisory.infrastructure import orm as advisory  # noqa: F401
from app.diagnosis.infrastructure import orm as diagnosis  # noqa: F401
from app.distribution.infrastructure import orm as distribution  # noqa: F401
from app.fieldwork.infrastructure import orm as fieldwork  # noqa: F401
from app.partners.infrastructure import orm as partners  # noqa: F401
from app.shared.infrastructure.orm_base import Base

__all__ = ["Base"]
