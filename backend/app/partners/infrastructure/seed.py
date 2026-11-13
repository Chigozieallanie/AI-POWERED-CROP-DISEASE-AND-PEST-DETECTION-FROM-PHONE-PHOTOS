import json
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.partners.infrastructure.orm import Plan


def seed_plans(session: Session, content_dir: Path) -> None:
    """Adds plans from plans.json that do not exist yet. Existing plans are left alone."""
    for item in json.loads((content_dir / "plans.json").read_text()):
        if session.scalar(select(Plan).where(Plan.name == item["name"])) is None:
            session.add(Plan(**item))
