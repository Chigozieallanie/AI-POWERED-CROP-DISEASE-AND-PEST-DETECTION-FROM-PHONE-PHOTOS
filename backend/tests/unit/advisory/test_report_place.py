import pytest

from app.advisory.application.report_place import ReportPlace
from app.shared.domain.errors import NotFound

from ..fakes import FakeUnitOfWorkBase


class FakePlaces:
    def __init__(self, ids: set[int]) -> None:
        self.ids = ids

    def exists(self, place_id: int) -> bool:
        return place_id in self.ids


class FakeReports:
    def __init__(self) -> None:
        self.rows: list[tuple[int, str]] = []

    def add(self, place_id: int, message: str) -> int:
        self.rows.append((place_id, message))
        return len(self.rows)


class FakeReportsUnitOfWork(FakeUnitOfWorkBase):
    def __init__(self, places: set[int]) -> None:
        super().__init__()
        self.places = FakePlaces(places)
        self.reports = FakeReports()


def test_unknown_place_not_found():
    with pytest.raises(NotFound) as error:
        ReportPlace(FakeReportsUnitOfWork(set()))(5, "Closed now")
    assert error.value.message == "That place does not exist."


def test_report_stored():
    uow = FakeReportsUnitOfWork({5})
    assert ReportPlace(uow)(5, "Closed now") == 1
    assert uow.reports.rows == [(5, "Closed now")] and uow.commits == 1
