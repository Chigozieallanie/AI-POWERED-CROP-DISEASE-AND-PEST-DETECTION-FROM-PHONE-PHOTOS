from dataclasses import replace
from datetime import datetime

from app.fieldwork.application.ports import (
    CodeRecord,
    FarmerData,
    FarmerRecord,
    ScanRecord,
)
from app.fieldwork.domain.access import WorkerAccess
from app.fieldwork.domain.scans import DuplicateScan

from ..fakes import FakeUnitOfWorkBase

PHONE = "+256772123456"
WORKER = WorkerAccess(
    worker_id=1, tenant_id=7, name="Amina", phone=PHONE, role="worker", active=True,
    organisation="Acme Agri", org_active=True, plan="starter", worker_tools=True,
)


class FakeSender:
    def __init__(self) -> None:
        self.sent: list[tuple[str, str]] = []

    def send(self, phone: str, code: str) -> None:
        self.sent.append((phone, code))


class FakeCodes:
    def __init__(self) -> None:
        self.rows: list[dict] = []

    def count_since(self, phone: str, since: datetime) -> int:
        return sum(1 for r in self.rows if r["phone"] == phone and r["created_at"] > since)

    def add(self, phone: str, code_hash: str, expires_at: datetime, created_at: datetime) -> None:
        self.rows.append(
            {"id": len(self.rows) + 1, "phone": phone, "code_hash": code_hash, "expires_at": expires_at,
             "created_at": created_at, "attempts": 0, "consumed_at": None}
        )

    def latest_open(self, phone: str, now: datetime) -> CodeRecord | None:
        open_rows = [r for r in self.rows if r["phone"] == phone and r["consumed_at"] is None and r["expires_at"] > now]
        if not open_rows:
            return None
        r = max(open_rows, key=lambda r: r["created_at"])
        return CodeRecord(id=r["id"], code_hash=r["code_hash"], attempts=r["attempts"])

    def record_attempt(self, code_id: int, attempts: int) -> None:
        self.rows[code_id - 1]["attempts"] = attempts

    def consume(self, code_id: int, at: datetime) -> None:
        self.rows[code_id - 1]["consumed_at"] = at


class FakeWorkers:
    def __init__(self, workers: list[WorkerAccess]) -> None:
        self.workers = workers

    def by_phone(self, phone: str) -> WorkerAccess | None:
        return next((w for w in self.workers if w.phone == phone), None)


class FakeSessions:
    def __init__(self, workers: FakeWorkers) -> None:
        self.workers = workers
        self.rows: dict[int, tuple[int, str, datetime]] = {}

    def add(self, worker_id: int, token_hash: str, expires_at: datetime) -> None:
        self.rows[len(self.rows) + 1] = (worker_id, token_hash, expires_at)

    def find(self, token_hash: str, now: datetime) -> tuple[int, WorkerAccess] | None:
        for session_id, (worker_id, digest, expires) in self.rows.items():
            if digest == token_hash and expires > now:
                return session_id, next(w for w in self.workers.workers if w.worker_id == worker_id)
        return None

    def delete(self, session_id: int) -> None:
        self.rows.pop(session_id, None)


class FakeFarmers:
    def __init__(self) -> None:
        self.rows: dict[int, FarmerRecord] = {}

    def get(self, farmer_id: int) -> FarmerRecord | None:
        return self.rows.get(farmer_id)

    def add(self, tenant_id: int, created_by: int, data: FarmerData) -> FarmerRecord:
        record = FarmerRecord(id=len(self.rows) + 1, tenant_id=tenant_id, created_at=None, updated_at=None, **vars(data))
        self.rows[record.id] = record
        return record

    def update(self, farmer_id: int, data: FarmerData) -> FarmerRecord:
        self.rows[farmer_id] = replace(self.rows[farmer_id], **vars(data))
        return self.rows[farmer_id]

    def delete(self, farmer_id: int) -> None:
        del self.rows[farmer_id]


class FakeScans:
    def __init__(self) -> None:
        self.rows: list[ScanRecord] = []
        self.race_with: ScanRecord | None = None  # Stored by a parallel request at add time.

    def by_client_id(self, tenant_id: int, client_id: str) -> ScanRecord | None:
        return next((s for s in self.rows if s.tenant_id == tenant_id and s.client_id == client_id), None)

    def add(self, scan: ScanRecord) -> ScanRecord:
        if self.race_with is not None:
            self.rows.append(self.race_with)
            self.race_with = None
            raise DuplicateScan()
        stored = replace(scan, id=len(self.rows) + 1)
        self.rows.append(stored)
        return stored


class FakeFieldworkUnitOfWork(FakeUnitOfWorkBase):
    def __init__(self, workers: list[WorkerAccess] = (WORKER,)) -> None:
        super().__init__()
        self.rollbacks = 0
        self.codes = FakeCodes()
        self.workers = FakeWorkers(list(workers))
        self.sessions = FakeSessions(self.workers)
        self.farmers = FakeFarmers()
        self.scans = FakeScans()

    def rollback(self) -> None:
        self.rollbacks += 1
