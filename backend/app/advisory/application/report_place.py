from typing import Protocol

from app.shared.domain.errors import NotFound
from app.shared.domain.unit_of_work import UnitOfWork


class PlaceRepository(Protocol):
    def exists(self, place_id: int) -> bool: ...


class ReportRepository(Protocol):
    def add(self, place_id: int, message: str) -> int: ...


class ReportsUnitOfWork(UnitOfWork, Protocol):
    places: PlaceRepository
    reports: ReportRepository


class ReportPlace:
    """A farmer reports that a help place's details are wrong."""

    def __init__(self, uow: ReportsUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, place_id: int, message: str) -> int:
        with self.uow:
            if not self.uow.places.exists(place_id):
                raise NotFound("not_found", "That place does not exist.")
            new_id = self.uow.reports.add(place_id, message)
            self.uow.commit()
        return new_id
