"""Read-only views for classes, advice and nearby places."""

from sqlalchemy import select, text
from sqlalchemy.orm import Session

from app.advisory.infrastructure.orm import Advice, PlaceType, ProblemClass


def list_classes(session: Session) -> list[ProblemClass]:
    return list(session.scalars(select(ProblemClass).order_by(ProblemClass.crop, ProblemClass.id)))


def referral_types(session: Session) -> dict[str, str | None]:
    """Class id to the kind of place a farmer should go to."""
    return {
        c.id: (c.referral_type.value if c.referral_type else None)
        for c in session.scalars(select(ProblemClass))
    }


def find_advice(session: Session, class_id: str, language: str) -> Advice | None:
    return session.scalar(select(Advice).where(Advice.class_id == class_id, Advice.language == language))


def nearby_places(
    session: Session, type: PlaceType, lat: float, lng: float, radius_km: float, limit: int
) -> list[dict]:
    rows = session.execute(
        text(
            """
            WITH origin AS (
                SELECT ST_SetSRID(ST_MakePoint(:lng, :lat), 4326)::geography AS point
            )
            SELECT p.id, p.type, p.name, p.phone, p.latitude, p.longitude, p.district,
                   p.landmark, p.hours, p.stocks, p.certified, p.last_checked, p.is_sample,
                   ST_Distance(p.location, origin.point) / 1000 AS distance_km
            FROM places p, origin
            WHERE p.type = :type AND ST_DWithin(p.location, origin.point, :radius_m)
            ORDER BY distance_km
            LIMIT :limit
            """
        ),
        {"lat": lat, "lng": lng, "type": type.value, "radius_m": radius_km * 1000, "limit": limit},
    ).mappings()
    return [dict(row) for row in rows]
