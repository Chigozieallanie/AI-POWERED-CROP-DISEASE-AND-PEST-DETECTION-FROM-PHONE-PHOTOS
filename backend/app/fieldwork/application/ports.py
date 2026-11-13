from dataclasses import dataclass
from datetime import datetime
from typing import Protocol

from app.fieldwork.domain.access import WorkerAccess
from app.shared.domain.crop import Crop
from app.shared.domain.unit_of_work import UnitOfWork


@dataclass(frozen=True)
class CodeRecord:
    id: int
    code_hash: str
    attempts: int


@dataclass(frozen=True)
class FarmerData:
    name: str
    phone: str | None
    village: str | None
    district: str | None
    notes: str | None


@dataclass(frozen=True)
class FarmerRecord:
    id: int
    tenant_id: int
    name: str
    phone: str | None
    village: str | None
    district: str | None
    notes: str | None
    created_at: datetime | None
    updated_at: datetime | None


@dataclass(frozen=True)
class ScanRecord:
    id: int | None
    tenant_id: int
    farmer_id: int
    worker_id: int | None
    client_id: str
    crop: Crop
    verdict: str
    primary_class: str | None
    findings: list
    model_version: str
    scanned_at: datetime


@dataclass(frozen=True)
class OrganisationStatus:
    name: str
    active: bool
    plan: str
    worker_tools: bool


class Organisations(Protocol):
    """Asks the partners area about a worker's organisation. Wired in app/wiring.py."""

    def status(self, tenant_id: int) -> OrganisationStatus | None: ...


class CodeSender(Protocol):
    def send(self, phone: str, code: str) -> None: ...


class SignInCodes(Protocol):
    def count_since(self, phone: str, since: datetime) -> int: ...

    def add(self, phone: str, code_hash: str, expires_at: datetime, created_at: datetime) -> None: ...

    def latest_open(self, phone: str, now: datetime) -> CodeRecord | None:
        """Newest unused, unexpired code, locked until commit."""
        ...

    def record_attempt(self, code_id: int, attempts: int) -> None: ...

    def consume(self, code_id: int, at: datetime) -> None: ...


class Workers(Protocol):
    def by_phone(self, phone: str) -> WorkerAccess | None: ...


class Sessions(Protocol):
    def add(self, worker_id: int, token_hash: str, expires_at: datetime) -> None: ...

    def find(self, token_hash: str, now: datetime) -> tuple[int, WorkerAccess] | None: ...

    def delete(self, session_id: int) -> None: ...


class Farmers(Protocol):
    def get(self, farmer_id: int) -> FarmerRecord | None: ...

    def add(self, tenant_id: int, created_by: int, data: FarmerData) -> FarmerRecord: ...

    def update(self, farmer_id: int, data: FarmerData) -> FarmerRecord: ...

    def delete(self, farmer_id: int) -> None: ...


class Scans(Protocol):
    def by_client_id(self, tenant_id: int, client_id: str) -> ScanRecord | None: ...

    def add(self, scan: ScanRecord) -> ScanRecord:
        """Raises DuplicateScan if the organisation already has this client_id."""
        ...


class FieldworkUnitOfWork(UnitOfWork, Protocol):
    codes: SignInCodes
    workers: Workers
    sessions: Sessions
    farmers: Farmers
    scans: Scans
