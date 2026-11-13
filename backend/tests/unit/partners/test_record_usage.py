from app.partners.application.usage_events import RecordUsage

from ..fakes import FakeUnitOfWorkBase


class FakeEvents:
    def __init__(self) -> None:
        self.rows: list[tuple] = []

    def add(self, *values) -> None:
        self.rows.append(values)


class FakeUsageUnitOfWork(FakeUnitOfWorkBase):
    def __init__(self) -> None:
        super().__init__()
        self.usage_events = FakeEvents()


def test_records_route_template_and_commits():
    uow = FakeUsageUnitOfWork()
    RecordUsage(uow)(7, "/v1/places/nearby", 200, 12)
    assert uow.usage_events.rows == [(7, "/v1/places/nearby", 200, 12)]
    assert uow.commits == 1
