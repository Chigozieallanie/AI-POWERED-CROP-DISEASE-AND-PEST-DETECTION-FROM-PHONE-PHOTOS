"""Read-only views. They return ORM rows for the response schemas."""

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.partners.infrastructure.orm import Plan, Tenant, UpgradeRequest


def list_plans(session: Session) -> list[Plan]:
    return list(session.scalars(select(Plan).order_by(Plan.price_ugx)))


def active_tenant_by_slug(session: Session, slug: str) -> Tenant | None:
    return session.scalar(select(Tenant).where(Tenant.slug == slug, Tenant.is_active.is_(True)))


def upgrade_requests(session: Session, tenant_id: int) -> list[UpgradeRequest]:
    return list(
        session.scalars(
            select(UpgradeRequest)
            .where(UpgradeRequest.tenant_id == tenant_id)
            .order_by(UpgradeRequest.created_at.desc())
        )
    )


def upgrade_request(session: Session, request_id: int) -> UpgradeRequest | None:
    return session.get(UpgradeRequest, request_id)
