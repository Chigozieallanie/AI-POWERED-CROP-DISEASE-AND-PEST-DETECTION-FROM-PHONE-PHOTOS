from datetime import datetime

from sqlalchemy import delete, func, select, text, update
from sqlalchemy.orm import Session

from app.partners.domain.plans import Organisation, PlanTerms
from app.partners.infrastructure.orm import (
    ApiKey,
    KeyStatus,
    Plan,
    Tenant,
    UpgradeRequest,
    UpgradeStatus,
    UsageCounter,
    UsageEvent,
)
from app.shared.infrastructure.unit_of_work import SqlUnitOfWork


def plan_terms(plan: Plan) -> PlanTerms:
    return PlanTerms(
        id=plan.id,
        name=plan.name,
        monthly_quota=plan.monthly_quota,
        rate_limit_per_minute=plan.rate_limit_per_minute,
        price_ugx=plan.price_ugx,
        worker_tools=bool((plan.features or {}).get("worker_tools")),
    )


def to_organisation(tenant: Tenant) -> Organisation:
    return Organisation(id=tenant.id, name=tenant.name, active=tenant.is_active, plan=plan_terms(tenant.plan))


class SqlApiKeys:
    def __init__(self, session: Session) -> None:
        self.session = session

    def find_active(self, key_hash: str) -> Organisation | None:
        key = self.session.scalar(
            select(ApiKey).where(ApiKey.key_hash == key_hash, ApiKey.status == KeyStatus.active)
        )
        return to_organisation(key.tenant) if key else None

    def touch(self, key_hash: str, at: datetime) -> None:
        self.session.execute(update(ApiKey).where(ApiKey.key_hash == key_hash).values(last_used_at=at))

    def add(self, tenant_id: int, key_hash: str, prefix: str) -> None:
        self.session.add(ApiKey(tenant_id=tenant_id, key_hash=key_hash, prefix=prefix))


class SqlUsageCounters:
    def __init__(self, session: Session) -> None:
        self.session = session

    def consume(self, tenant_id: int, bucket: str, limit: int) -> int | None:
        if limit <= 0:
            return None
        return self.session.execute(
            text(
                """
                INSERT INTO usage_counters (tenant_id, bucket, count)
                VALUES (:tenant_id, :bucket, 1)
                ON CONFLICT (tenant_id, bucket) DO UPDATE
                    SET count = usage_counters.count + 1
                    WHERE usage_counters.count < :limit
                RETURNING count
                """
            ),
            {"tenant_id": tenant_id, "bucket": bucket, "limit": limit},
        ).scalar()

    def drop_old_minutes(self, tenant_id: int, keep_bucket: str) -> None:
        self.session.execute(
            delete(UsageCounter).where(
                UsageCounter.tenant_id == tenant_id,
                UsageCounter.bucket.like("minute:%"),
                UsageCounter.bucket != keep_bucket,
            )
        )

    def count(self, tenant_id: int, bucket: str) -> int:
        counter = self.session.get(UsageCounter, (tenant_id, bucket))
        return counter.count if counter else 0


class SqlUsageEvents:
    def __init__(self, session: Session) -> None:
        self.session = session

    def add(self, tenant_id: int, endpoint: str, status: int, latency_ms: int) -> None:
        self.session.add(UsageEvent(tenant_id=tenant_id, endpoint=endpoint, status=status, latency_ms=latency_ms))


class SqlPlans:
    def __init__(self, session: Session) -> None:
        self.session = session

    def get(self, plan_id: int) -> PlanTerms | None:
        plan = self.session.get(Plan, plan_id)
        return plan_terms(plan) if plan else None


class SqlUpgrades:
    def __init__(self, session: Session) -> None:
        self.session = session

    def pending_count(self, tenant_id: int) -> int:
        return self.session.scalar(
            select(func.count())
            .select_from(UpgradeRequest)
            .where(UpgradeRequest.tenant_id == tenant_id, UpgradeRequest.status == UpgradeStatus.pending)
        ) or 0

    def add(
        self, *, tenant_id: int, requested_by: int, plan_id: int, payment_reference: str, payer_phone: str
    ) -> int:
        row = UpgradeRequest(
            tenant_id=tenant_id,
            requested_by=requested_by,
            plan_id=plan_id,
            payment_reference=payment_reference,
            payer_phone=payer_phone,
        )
        self.session.add(row)
        self.session.flush()
        return row.id

    def get(self, request_id: int) -> dict | None:
        # Locked so two staff clicks cannot both decide the same request.
        row = self.session.scalar(
            select(UpgradeRequest).where(UpgradeRequest.id == request_id).with_for_update(of=UpgradeRequest)
        )
        if row is None:
            return None
        return {"tenant_id": row.tenant_id, "plan_id": row.plan_id, "status": row.status.value}

    def decide(self, request_id: int, status: str, at: datetime) -> None:
        row = self.session.get(UpgradeRequest, request_id)
        row.status = UpgradeStatus(status)
        row.decided_at = at


class SqlOrganisations:
    def __init__(self, session: Session) -> None:
        self.session = session

    def set_plan(self, tenant_id: int, plan_id: int) -> None:
        self.session.execute(update(Tenant).where(Tenant.id == tenant_id).values(plan_id=plan_id))


class SqlTenants:
    def __init__(self, session: Session) -> None:
        self.session = session

    def id_by_slug(self, slug: str) -> int | None:
        return self.session.scalar(select(Tenant.id).where(Tenant.slug == slug))

    def plan_id_by_name(self, name: str) -> int | None:
        return self.session.scalar(select(Plan.id).where(Plan.name == name))

    def add(self, name: str, slug: str, plan_id: int) -> int:
        tenant = Tenant(name=name, slug=slug, plan_id=plan_id)
        self.session.add(tenant)
        self.session.flush()
        return tenant.id


class PartnersUnitOfWork(SqlUnitOfWork):
    def _attach(self, session: Session) -> None:
        self.keys = SqlApiKeys(session)
        self.counters = SqlUsageCounters(session)
        self.usage_events = SqlUsageEvents(session)
        self.plans = SqlPlans(session)
        self.upgrades = SqlUpgrades(session)
        self.organisations = SqlOrganisations(session)
        self.tenants = SqlTenants(session)
