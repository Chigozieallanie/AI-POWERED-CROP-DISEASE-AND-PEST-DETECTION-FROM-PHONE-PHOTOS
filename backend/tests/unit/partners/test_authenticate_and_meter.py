from datetime import UTC, datetime, timedelta

import pytest

from app.partners.application.access import AuthenticateKey, MeterRequest
from app.partners.domain.keys import hash_key
from app.shared.domain.errors import RateLimited, Unauthorized

from ..fakes import FixedClock
from .fakes import FakeKeys, FakePartnersUnitOfWork, organisation

NOW = datetime(2026, 11, 13, 9, 5, 42, tzinfo=UTC)


@pytest.mark.parametrize("raw", [None, "ck_unknown"])
def test_missing_or_unknown_key_rejected(raw):
    with pytest.raises(Unauthorized) as error:
        AuthenticateKey(FakePartnersUnitOfWork(), FixedClock(NOW))(raw)
    assert error.value.code == "invalid_api_key"
    assert error.value.message == "Send a valid key in the X-API-Key header."


def test_inactive_organisation_rejected():
    uow = FakePartnersUnitOfWork(FakeKeys({hash_key("k"): organisation(active=False)}))
    with pytest.raises(Unauthorized):
        AuthenticateKey(uow, FixedClock(NOW))("k")


def test_good_key_returns_organisation_and_records_use():
    uow = FakePartnersUnitOfWork(FakeKeys({hash_key("k"): organisation()}))
    org = AuthenticateKey(uow, FixedClock(NOW))("k")
    assert org.id == 7
    assert uow.keys.touched == [(hash_key("k"), NOW)]
    assert uow.commits == 1


def test_under_limits_passes_and_counts():
    uow = FakePartnersUnitOfWork()
    MeterRequest(uow, FixedClock(NOW))(organisation())
    assert uow.counters.count(7, "minute:2026-11-13T09:05") == 1
    assert uow.counters.count(7, "month:2026-11") == 1
    assert uow.commits == 1


def test_minute_limit_raises_with_retry_after_and_keeps_count():
    uow = FakePartnersUnitOfWork()
    meter = MeterRequest(uow, FixedClock(NOW))
    meter(organisation())
    meter(organisation())
    with pytest.raises(RateLimited) as error:
        meter(organisation())
    assert (error.value.code, error.value.message) == ("rate_limited", "Too many requests this minute.")
    assert error.value.retry_after == 18
    assert uow.commits == 3  # The rejected call still commits.


def test_monthly_quota_raises_and_commits():
    uow = FakePartnersUnitOfWork()
    for minute in range(5):
        MeterRequest(uow, FixedClock(NOW + timedelta(minutes=minute)))(organisation())
    with pytest.raises(RateLimited) as error:
        MeterRequest(uow, FixedClock(NOW + timedelta(minutes=9)))(organisation())
    assert (error.value.code, error.value.message) == ("quota_exceeded", "This plan's monthly quota is used up.")
    assert error.value.retry_after is None
    assert uow.commits == 6


def test_first_hit_of_new_minute_drops_old_minutes():
    uow = FakePartnersUnitOfWork()
    MeterRequest(uow, FixedClock(NOW))(organisation())
    MeterRequest(uow, FixedClock(NOW + timedelta(minutes=1)))(organisation())
    assert uow.counters.count(7, "minute:2026-11-13T09:05") == 0
    assert uow.counters.dropped[-1] == (7, "minute:2026-11-13T09:06")
