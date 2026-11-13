from typing import Protocol

from app.shared.domain.unit_of_work import UnitOfWork


class UsageEventRepository(Protocol):
    def add(self, tenant_id: int, endpoint: str, status: int, latency_ms: int) -> None: ...


class UsageUnitOfWork(UnitOfWork, Protocol):
    usage_events: UsageEventRepository


class RecordUsage:
    """One row per partner call. The route template is stored, never query values."""

    def __init__(self, uow: UsageUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, tenant_id: int, endpoint: str, status: int, latency_ms: int) -> None:
        with self.uow:
            self.uow.usage_events.add(tenant_id, endpoint, status, latency_ms)
            self.uow.commit()
