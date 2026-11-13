from datetime import UTC, datetime

import pytest

from app.partners.application.upgrades import DecideUpgrade, RequestUpgrade
from app.shared.domain.errors import Conflict, Invalid

from ..fakes import FixedClock
from .fakes import FakePartnersUnitOfWork

NOW = datetime(2026, 11, 13, 9, 0, tzinfo=UTC)


def request(uow, plan_id=2, reference=" MM123 "):
    return RequestUpgrade(uow, normalise=lambda phone: "+256" + phone[-9:])(
        tenant_id=7, worker_id=3, plan_id=plan_id, payment_reference=reference, payer_phone="0772123456"
    )


@pytest.mark.parametrize("plan_id", [1, 99])
def test_free_or_missing_plan_rejected(plan_id):
    with pytest.raises(Invalid) as error:
        request(FakePartnersUnitOfWork(), plan_id)
    assert (error.value.code, error.value.message) == ("invalid_plan", "Choose a paid plan.")


def test_second_pending_request_rejected():
    uow = FakePartnersUnitOfWork()
    request(uow)
    with pytest.raises(Conflict) as error:
        request(uow)
    assert error.value.code == "already_pending"
    assert error.value.message == "An upgrade request is already waiting for staff."


def test_good_request_stored_trimmed_and_normalised():
    uow = FakePartnersUnitOfWork()
    new_id = request(uow)
    row = uow.upgrades.get(new_id)
    assert row["payment_reference"] == "MM123"
    assert row["payer_phone"] == "+256772123456"
    assert (row["tenant_id"], row["requested_by"], row["plan_id"]) == (7, 3, 2)
    assert uow.commits == 1


def test_approve_moves_organisation_to_plan():
    uow = FakePartnersUnitOfWork()
    new_id = request(uow)
    DecideUpgrade(uow, FixedClock(NOW))(new_id, approve=True)
    assert uow.upgrades.get(new_id)["status"] == "approved"
    assert uow.upgrades.get(new_id)["decided_at"] == NOW
    assert uow.organisations.plan_of == {7: 2}


def test_reject_leaves_plan():
    uow = FakePartnersUnitOfWork()
    new_id = request(uow)
    DecideUpgrade(uow, FixedClock(NOW))(new_id, approve=False)
    assert uow.upgrades.get(new_id)["status"] == "rejected"
    assert uow.organisations.plan_of == {}


def test_deciding_twice_fails():
    uow = FakePartnersUnitOfWork()
    new_id = request(uow)
    DecideUpgrade(uow, FixedClock(NOW))(new_id, approve=True)
    with pytest.raises(ValueError, match="Only pending requests can be decided."):
        DecideUpgrade(uow, FixedClock(NOW))(new_id, approve=False)


def test_plan_checked_before_phone():
    def reject_phone(phone: str) -> str:
        raise AssertionError("phone must not be checked for a bad plan")

    with pytest.raises(Invalid) as error:
        RequestUpgrade(FakePartnersUnitOfWork(), normalise=reject_phone)(
            tenant_id=7, worker_id=3, plan_id=1, payment_reference="MM123", payer_phone="x"
        )
    assert error.value.code == "invalid_plan"
