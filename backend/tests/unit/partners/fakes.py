from datetime import datetime

from app.partners.domain.plans import Organisation, PlanTerms

from ..fakes import FakeUnitOfWorkBase

STARTER = PlanTerms(id=2, name="starter", monthly_quota=5, rate_limit_per_minute=2, price_ugx=150000, worker_tools=True)
FREE = PlanTerms(id=1, name="free", monthly_quota=100, rate_limit_per_minute=10, price_ugx=0, worker_tools=False)


def organisation(active: bool = True, plan: PlanTerms = STARTER) -> Organisation:
    return Organisation(id=7, name="Acme Agri", active=active, plan=plan)


class FakeKeys:
    def __init__(self, keys: dict[str, Organisation] | None = None) -> None:
        self.keys = keys or {}
        self.touched: list[tuple[str, datetime]] = []

    def find_active(self, key_hash: str) -> Organisation | None:
        return self.keys.get(key_hash)

    def touch(self, key_hash: str, at: datetime) -> None:
        self.touched.append((key_hash, at))


class FakeCounters:
    def __init__(self) -> None:
        self.counts: dict[tuple[int, str], int] = {}
        self.dropped: list[tuple[int, str]] = []

    def consume(self, tenant_id: int, bucket: str, limit: int) -> int | None:
        current = self.counts.get((tenant_id, bucket), 0)
        if limit <= 0 or current >= limit:
            return None
        self.counts[(tenant_id, bucket)] = current + 1
        return current + 1

    def drop_old_minutes(self, tenant_id: int, keep_bucket: str) -> None:
        self.dropped.append((tenant_id, keep_bucket))
        self.counts = {
            k: v for k, v in self.counts.items()
            if not (k[0] == tenant_id and k[1].startswith("minute:") and k[1] != keep_bucket)
        }

    def count(self, tenant_id: int, bucket: str) -> int:
        return self.counts.get((tenant_id, bucket), 0)


class FakePlans:
    def __init__(self, plans: list[PlanTerms]) -> None:
        self.plans = {p.id: p for p in plans}

    def get(self, plan_id: int) -> PlanTerms | None:
        return self.plans.get(plan_id)


class FakeUpgrades:
    def __init__(self) -> None:
        self.rows: dict[int, dict] = {}

    def pending_count(self, tenant_id: int) -> int:
        return sum(1 for r in self.rows.values() if r["tenant_id"] == tenant_id and r["status"] == "pending")

    def add(self, **values) -> int:
        new_id = len(self.rows) + 1
        self.rows[new_id] = {"id": new_id, "status": "pending", "decided_at": None, **values}
        return new_id

    def get(self, request_id: int) -> dict | None:
        return self.rows.get(request_id)

    def decide(self, request_id: int, status: str, at: datetime) -> None:
        self.rows[request_id].update(status=status, decided_at=at)


class FakeOrganisations:
    def __init__(self) -> None:
        self.plan_of: dict[int, int] = {}

    def set_plan(self, tenant_id: int, plan_id: int) -> None:
        self.plan_of[tenant_id] = plan_id


class FakePartnersUnitOfWork(FakeUnitOfWorkBase):
    def __init__(self, keys: FakeKeys | None = None, plans: list[PlanTerms] = (FREE, STARTER)) -> None:
        super().__init__()
        self.keys = keys or FakeKeys()
        self.counters = FakeCounters()
        self.plans = FakePlans(list(plans))
        self.upgrades = FakeUpgrades()
        self.organisations = FakeOrganisations()
