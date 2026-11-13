from collections.abc import Callable
from dataclasses import replace

from app.fieldwork.application.ports import (
    FarmerData,
    FarmerRecord,
    FieldworkUnitOfWork,
)
from app.fieldwork.domain.access import WorkerAccess
from app.shared.domain.errors import NotFound


def own_farmer(uow: FieldworkUnitOfWork, access: WorkerAccess, farmer_id: int) -> FarmerRecord:
    farmer = uow.farmers.get(farmer_id)
    # Another organisation's farmer looks the same as a missing one.
    if farmer is None or farmer.tenant_id != access.tenant_id:
        raise NotFound("not_found", "That farmer does not exist.")
    return farmer


class GetFarmer:
    def __init__(self, uow: FieldworkUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, access: WorkerAccess, farmer_id: int) -> FarmerRecord:
        with self.uow:
            return own_farmer(self.uow, access, farmer_id)


class SaveFarmer:
    """Adds a farmer, or updates one when farmer_id is given."""

    def __init__(self, uow: FieldworkUnitOfWork, normalise: Callable[[str], str]) -> None:
        self.uow = uow
        self.normalise = normalise

    def __call__(self, access: WorkerAccess, data: FarmerData, farmer_id: int | None = None) -> FarmerRecord:
        with self.uow:
            # The farmer is checked first, so another organisation's farmer is always "not found".
            if farmer_id is not None:
                own_farmer(self.uow, access, farmer_id)
            if data.phone:
                data = replace(data, phone=self.normalise(data.phone))
            if farmer_id is None:
                farmer = self.uow.farmers.add(access.tenant_id, access.worker_id, data)
            else:
                farmer = self.uow.farmers.update(farmer_id, data)
            self.uow.commit()
        return farmer


class DeleteFarmer:
    def __init__(self, uow: FieldworkUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, access: WorkerAccess, farmer_id: int) -> None:
        with self.uow:
            own_farmer(self.uow, access, farmer_id)
            self.uow.farmers.delete(farmer_id)
            self.uow.commit()
