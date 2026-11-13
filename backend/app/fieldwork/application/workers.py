from collections.abc import Callable
from typing import Protocol

from app.shared.domain.unit_of_work import UnitOfWork


class WorkerStore(Protocol):
    def add(self, tenant_id: int, phone: str, name: str, role: str) -> int: ...


class WorkersUnitOfWork(UnitOfWork, Protocol):
    workers: WorkerStore


class AddWorker:
    """Staff add a paid-tier worker who will sign in by phone."""

    def __init__(self, uow: WorkersUnitOfWork, normalise: Callable[[str], str]) -> None:
        self.uow = uow
        self.normalise = normalise

    def __call__(self, tenant_id: int, phone: str, name: str, role: str) -> int:
        clean = self.normalise(phone)
        with self.uow:
            new_id = self.uow.workers.add(tenant_id, clean, name, role)
            self.uow.commit()
        return new_id
