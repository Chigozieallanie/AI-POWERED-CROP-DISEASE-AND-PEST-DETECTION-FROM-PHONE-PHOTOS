from app.fieldwork.application.workers import AddWorker

from ..fakes import FakeUnitOfWorkBase


class FakeWorkerStore:
    def __init__(self) -> None:
        self.rows: list[tuple] = []

    def add(self, tenant_id: int, phone: str, name: str, role: str) -> int:
        self.rows.append((tenant_id, phone, name, role))
        return len(self.rows)


class FakeUow(FakeUnitOfWorkBase):
    def __init__(self) -> None:
        super().__init__()
        self.workers = FakeWorkerStore()


def test_add_worker_normalises_phone():
    uow = FakeUow()
    AddWorker(uow, lambda raw: "+256" + raw[-9:])(7, "0772123456", "Amina", "admin")
    assert uow.workers.rows == [(7, "+256772123456", "Amina", "admin")] and uow.commits == 1
