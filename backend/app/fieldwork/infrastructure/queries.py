"""Read-only views: farmer lists, scan lists and reports."""

from datetime import datetime

from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.fieldwork.domain.reports import search_pattern
from app.fieldwork.infrastructure.orm import Farmer, FarmerScan


def list_farmers(session: Session, tenant_id: int, q: str | None, limit: int, offset: int) -> list[Farmer]:
    query = select(Farmer).where(Farmer.tenant_id == tenant_id)
    if q:
        pattern = search_pattern(q)
        query = query.where(or_(Farmer.name.ilike(pattern), Farmer.village.ilike(pattern)))
    return list(session.scalars(query.order_by(Farmer.name).limit(limit).offset(offset)))


def list_scans(session: Session, farmer_id: int) -> list[FarmerScan]:
    return list(
        session.scalars(select(FarmerScan).where(FarmerScan.farmer_id == farmer_id).order_by(FarmerScan.scanned_at.desc()))
    )


def report_summary(session: Session, tenant_id: int, begin: datetime, finish: datetime) -> dict:
    scope = (FarmerScan.tenant_id == tenant_id, FarmerScan.scanned_at.between(begin, finish))
    by_problem = session.execute(
        select(FarmerScan.crop, FarmerScan.verdict, FarmerScan.primary_class, func.count())
        .where(*scope)
        .group_by(FarmerScan.crop, FarmerScan.verdict, FarmerScan.primary_class)
        .order_by(func.count().desc())
    ).all()
    by_village = session.execute(
        select(Farmer.village, FarmerScan.primary_class, func.count())
        .join(Farmer, Farmer.id == FarmerScan.farmer_id)
        .where(*scope, FarmerScan.primary_class.is_not(None))
        .group_by(Farmer.village, FarmerScan.primary_class)
        .order_by(func.count().desc())
    ).all()
    farmers = session.scalar(select(func.count(func.distinct(FarmerScan.farmer_id))).where(*scope))
    return {
        "start": begin.date(),
        "end": finish.date(),
        "scans": sum(row[3] for row in by_problem),
        "farmers": farmers or 0,
        "by_problem": [
            {"crop": crop.value, "verdict": verdict, "class_id": cls, "count": count}
            for crop, verdict, cls, count in by_problem
        ],
        "by_village": [
            {"village": village or "Unknown", "class_id": cls, "count": count} for village, cls, count in by_village
        ],
    }


def export_rows(session: Session, tenant_id: int, begin: datetime, finish: datetime) -> list[tuple]:
    rows = session.execute(
        select(FarmerScan, Farmer)
        .join(Farmer, Farmer.id == FarmerScan.farmer_id)
        .where(FarmerScan.tenant_id == tenant_id, FarmerScan.scanned_at.between(begin, finish))
        .order_by(FarmerScan.scanned_at)
    ).all()
    return [
        (
            scan.scanned_at.isoformat(), farmer.name, farmer.village, farmer.district,
            scan.crop.value, scan.verdict, scan.primary_class, scan.model_version,
        )
        for scan, farmer in rows
    ]
