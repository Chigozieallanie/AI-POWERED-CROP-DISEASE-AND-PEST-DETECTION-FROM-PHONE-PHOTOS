import csv
import json
from datetime import date
from pathlib import Path

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.advisory.infrastructure.orm import (
    Advice,
    ClassKind,
    Place,
    PlaceType,
    ProblemClass,
)
from app.shared.domain.crop import Crop

TRUE_VALUES = {"1", "true", "yes", "y"}


def seed_content(session: Session, content_dir: Path) -> None:
    for item in json.loads((content_dir / "classes.json").read_text()):
        session.merge(
            ProblemClass(
                id=item["id"],
                crop=Crop(item["crop"]),
                kind=ClassKind(item["kind"]),
                name=item["name"],
                technical_name=item.get("technical_name"),
                referral_type=PlaceType(item["referral_type"]) if item.get("referral_type") else None,
            )
        )
    session.flush()

    # Existing advice is left alone so a re-seed cannot undo an agronomist's review.
    for item in json.loads((content_dir / "advice.en.json").read_text()):
        exists = session.scalar(
            select(Advice).where(Advice.class_id == item["class_id"], Advice.language == "en")
        )
        if exists is None:
            session.add(Advice(language="en", **item))

    if not (session.scalar(select(func.count()).select_from(Place)) or 0):
        add_places(session, content_dir / "sample_places.csv")


def add_places(session: Session, path: Path) -> int:
    with path.open(newline="") as handle:
        rows = list(csv.DictReader(handle))
    for row in rows:
        session.add(
            Place(
                type=PlaceType(row["type"]),
                name=row["name"],
                phone=row.get("phone") or None,
                latitude=float(row["latitude"]),
                longitude=float(row["longitude"]),
                district=row["district"],
                landmark=row.get("landmark") or None,
                hours=row.get("hours") or None,
                stocks=row.get("stocks") or None,
                certified=row.get("certified", "").strip().lower() in TRUE_VALUES,
                last_checked=date.fromisoformat(row["last_checked"]) if row.get("last_checked") else None,
                source=row.get("source") or None,
                # A row is sample data unless the file says otherwise.
                is_sample=row.get("is_sample", "true").strip().lower() in TRUE_VALUES,
            )
        )
    return len(rows)
