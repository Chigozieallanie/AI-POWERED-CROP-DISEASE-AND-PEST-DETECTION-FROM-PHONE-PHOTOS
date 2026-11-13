from dataclasses import replace

from app.fieldwork.application.farmers import own_farmer
from app.fieldwork.application.ports import FieldworkUnitOfWork, ScanRecord
from app.fieldwork.domain.access import WorkerAccess
from app.fieldwork.domain.scans import DuplicateScan, first_class


class SyncScan:
    """Stores a scan made offline. The app retries, so one client_id is stored once.

    Returns the stored scan and whether this call created it.
    """

    def __init__(self, uow: FieldworkUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, access: WorkerAccess, farmer_id: int, scan: ScanRecord) -> tuple[ScanRecord, bool]:
        with self.uow:
            farmer = own_farmer(self.uow, access, farmer_id)
            existing = self.uow.scans.by_client_id(access.tenant_id, scan.client_id)
            if existing is not None:
                return existing, False
            new = replace(
                scan,
                id=None,
                tenant_id=access.tenant_id,
                farmer_id=farmer.id,
                worker_id=access.worker_id,
                primary_class=first_class(scan.findings),
            )
            try:
                stored = self.uow.scans.add(new)
                self.uow.commit()
            except DuplicateScan:
                # A parallel retry won the race; return the stored copy.
                self.uow.rollback()
                return self.uow.scans.by_client_id(access.tenant_id, scan.client_id), False
        return stored, True
