from datetime import datetime

from sqlalchemy import delete, func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.fieldwork.application.ports import (
    CodeRecord,
    FarmerData,
    FarmerRecord,
    Organisations,
    ScanRecord,
)
from app.fieldwork.domain.access import WorkerAccess
from app.fieldwork.domain.scans import DuplicateScan
from app.fieldwork.infrastructure.orm import (
    Farmer,
    FarmerScan,
    OtpCode,
    Worker,
    WorkerRole,
    WorkerSession,
)
from app.shared.infrastructure.unit_of_work import SqlUnitOfWork


def to_access(worker: Worker, organisations: Organisations) -> WorkerAccess:
    org = organisations.status(worker.tenant_id)
    return WorkerAccess(
        worker_id=worker.id,
        tenant_id=worker.tenant_id,
        name=worker.name,
        phone=worker.phone,
        role=worker.role.value,
        active=worker.is_active,
        organisation=org.name if org else "",
        org_active=bool(org and org.active),
        plan=org.plan if org else "",
        worker_tools=bool(org and org.worker_tools),
    )


def to_farmer(row: Farmer) -> FarmerRecord:
    return FarmerRecord(
        id=row.id, tenant_id=row.tenant_id, name=row.name, phone=row.phone, village=row.village,
        district=row.district, notes=row.notes, created_at=row.created_at, updated_at=row.updated_at,
    )


def to_scan(row: FarmerScan) -> ScanRecord:
    return ScanRecord(
        id=row.id, tenant_id=row.tenant_id, farmer_id=row.farmer_id, worker_id=row.worker_id,
        client_id=row.client_id, crop=row.crop, verdict=row.verdict, primary_class=row.primary_class,
        findings=row.findings, model_version=row.model_version, scanned_at=row.scanned_at,
    )


class SqlSignInCodes:
    def __init__(self, session: Session) -> None:
        self.session = session

    def count_since(self, phone: str, since: datetime) -> int:
        return self.session.scalar(
            select(func.count()).select_from(OtpCode).where(OtpCode.phone == phone, OtpCode.created_at > since)
        ) or 0

    def add(self, phone: str, code_hash: str, expires_at: datetime, created_at: datetime) -> None:
        self.session.add(OtpCode(phone=phone, code_hash=code_hash, expires_at=expires_at, created_at=created_at))

    def latest_open(self, phone: str, now: datetime) -> CodeRecord | None:
        otp = self.session.scalar(
            select(OtpCode)
            .where(OtpCode.phone == phone, OtpCode.consumed_at.is_(None), OtpCode.expires_at > now)
            .order_by(OtpCode.created_at.desc())
            .with_for_update()
        )
        return CodeRecord(id=otp.id, code_hash=otp.code_hash, attempts=otp.attempts) if otp else None

    def record_attempt(self, code_id: int, attempts: int) -> None:
        self.session.get(OtpCode, code_id).attempts = attempts

    def consume(self, code_id: int, at: datetime) -> None:
        self.session.get(OtpCode, code_id).consumed_at = at


class SqlWorkers:
    def __init__(self, session: Session, organisations: Organisations) -> None:
        self.session = session
        self.organisations = organisations

    def by_phone(self, phone: str) -> WorkerAccess | None:
        worker = self.session.scalar(select(Worker).where(Worker.phone == phone, Worker.is_active.is_(True)))
        return to_access(worker, self.organisations) if worker else None

    def add(self, tenant_id: int, phone: str, name: str, role: str) -> int:
        worker = Worker(tenant_id=tenant_id, phone=phone, name=name, role=WorkerRole(role))
        self.session.add(worker)
        self.session.flush()
        return worker.id


class SqlSessions:
    def __init__(self, session: Session, organisations: Organisations) -> None:
        self.session = session
        self.organisations = organisations

    def add(self, worker_id: int, token_hash: str, expires_at: datetime) -> None:
        self.session.add(WorkerSession(worker_id=worker_id, token_hash=token_hash, expires_at=expires_at))

    def find(self, token_hash: str, now: datetime) -> tuple[int, WorkerAccess] | None:
        row = self.session.scalar(
            select(WorkerSession).where(WorkerSession.token_hash == token_hash, WorkerSession.expires_at > now)
        )
        return (row.id, to_access(row.worker, self.organisations)) if row else None

    def delete(self, session_id: int) -> None:
        self.session.execute(delete(WorkerSession).where(WorkerSession.id == session_id))


class SqlFarmers:
    def __init__(self, session: Session) -> None:
        self.session = session

    def get(self, farmer_id: int) -> FarmerRecord | None:
        row = self.session.get(Farmer, farmer_id)
        return to_farmer(row) if row else None

    def add(self, tenant_id: int, created_by: int, data: FarmerData) -> FarmerRecord:
        row = Farmer(tenant_id=tenant_id, created_by=created_by, **vars(data))
        self.session.add(row)
        self.session.flush()
        self.session.refresh(row)
        return to_farmer(row)

    def update(self, farmer_id: int, data: FarmerData) -> FarmerRecord:
        row = self.session.get(Farmer, farmer_id)
        for key, value in vars(data).items():
            setattr(row, key, value)
        self.session.flush()
        self.session.refresh(row)
        return to_farmer(row)

    def delete(self, farmer_id: int) -> None:
        self.session.delete(self.session.get(Farmer, farmer_id))


class SqlScans:
    def __init__(self, session: Session) -> None:
        self.session = session

    def by_client_id(self, tenant_id: int, client_id: str) -> ScanRecord | None:
        row = self.session.scalar(
            select(FarmerScan).where(FarmerScan.tenant_id == tenant_id, FarmerScan.client_id == client_id)
        )
        return to_scan(row) if row else None

    def add(self, scan: ScanRecord) -> ScanRecord:
        values = vars(scan).copy()
        values.pop("id")
        row = FarmerScan(**values)
        self.session.add(row)
        try:
            self.session.flush()
        except IntegrityError as error:
            raise DuplicateScan() from error
        return to_scan(row)


class FieldworkUnitOfWork(SqlUnitOfWork):
    def __init__(self, session: Session, organisations: Organisations) -> None:
        self.organisations = organisations
        super().__init__(session)

    def _attach(self, session: Session) -> None:
        self.codes = SqlSignInCodes(session)
        self.workers = SqlWorkers(session, self.organisations)
        self.sessions = SqlSessions(session, self.organisations)
        self.farmers = SqlFarmers(session)
        self.scans = SqlScans(session)
