from datetime import UTC, datetime

from app.partners.application.access import MeterRequest, UsageThisMonth

from ..fakes import FixedClock
from .fakes import FakePartnersUnitOfWork, organisation

NOW = datetime(2026, 11, 13, 9, 5, 42, tzinfo=UTC)


def test_usage_reports_used_and_remaining():
    uow = FakePartnersUnitOfWork()
    MeterRequest(uow, FixedClock(NOW))(organisation())
    assert UsageThisMonth(uow, FixedClock(NOW))(organisation()) == {
        "plan": "starter", "period": "2026-11", "used": 1, "monthly_quota": 5, "remaining": 4,
    }


def test_remaining_never_negative():
    uow = FakePartnersUnitOfWork()
    uow.counters.counts[(7, "month:2026-11")] = 9
    assert UsageThisMonth(uow, FixedClock(NOW))(organisation())["remaining"] == 0
