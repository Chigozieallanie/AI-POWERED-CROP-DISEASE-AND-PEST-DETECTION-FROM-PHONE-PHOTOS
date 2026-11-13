from datetime import datetime
from typing import Protocol

from app.partners.domain.plans import Organisation, PlanTerms
from app.shared.domain.unit_of_work import UnitOfWork


class ApiKeyRepository(Protocol):
    def find_active(self, key_hash: str) -> Organisation | None: ...

    def touch(self, key_hash: str, at: datetime) -> None: ...


class UsageCounters(Protocol):
    def consume(self, tenant_id: int, bucket: str, limit: int) -> int | None:
        """Add one atomically. Returns the new count, or None at the limit."""
        ...

    def drop_old_minutes(self, tenant_id: int, keep_bucket: str) -> None: ...

    def count(self, tenant_id: int, bucket: str) -> int: ...


class PlanRepository(Protocol):
    def get(self, plan_id: int) -> PlanTerms | None: ...


class UpgradeRepository(Protocol):
    def pending_count(self, tenant_id: int) -> int: ...

    def add(
        self, *, tenant_id: int, requested_by: int, plan_id: int, payment_reference: str, payer_phone: str
    ) -> int: ...

    def get(self, request_id: int) -> dict | None:
        """Returns tenant_id, plan_id and status, or None."""
        ...

    def decide(self, request_id: int, status: str, at: datetime) -> None: ...


class OrganisationRepository(Protocol):
    def set_plan(self, tenant_id: int, plan_id: int) -> None: ...


class PartnersUnitOfWork(UnitOfWork, Protocol):
    keys: ApiKeyRepository
    counters: UsageCounters
    plans: PlanRepository
    upgrades: UpgradeRepository
    organisations: OrganisationRepository
