from dataclasses import dataclass


@dataclass(frozen=True)
class PlanTerms:
    id: int
    name: str
    monthly_quota: int
    rate_limit_per_minute: int
    price_ugx: int
    worker_tools: bool

    @property
    def is_paid(self) -> bool:
        return self.price_ugx > 0


@dataclass(frozen=True)
class Organisation:
    """A partner organisation (tenant) and the plan it is on."""

    id: int
    name: str
    active: bool
    plan: PlanTerms
