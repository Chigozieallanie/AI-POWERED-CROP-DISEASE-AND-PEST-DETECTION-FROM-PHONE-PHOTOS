from dataclasses import replace
from datetime import UTC, datetime, timedelta

import pytest

from app.fieldwork.application.sign_in import (
    CurrentWorker,
    RequestSignInCode,
    SignOut,
    VerifySignInCode,
)
from app.fieldwork.domain.sign_in import SignInPolicy, code_digest
from app.shared.domain.errors import RateLimited, Unauthorized

from ..fakes import FixedClock
from .fakes import PHONE, WORKER, FakeFieldworkUnitOfWork, FakeSender

NOW = datetime(2026, 11, 13, 9, 0, tzinfo=UTC)
POLICY = SignInPolicy(ttl_minutes=10, max_attempts=5, max_per_window=3, window_minutes=10, session_days=30)
SECRET = "test-secret"


def request(uow, sender, at=NOW, phone=PHONE):
    RequestSignInCode(uow, sender, FixedClock(at), POLICY, SECRET)(phone)


def sent_code(sender) -> str:
    return sender.sent[-1][1]


def verify(uow, code, at=NOW):
    return VerifySignInCode(uow, FixedClock(at), POLICY, SECRET)(PHONE, code)


def test_known_worker_gets_code():
    uow, sender = FakeFieldworkUnitOfWork(), FakeSender()
    request(uow, sender)
    assert len(sender.sent) == 1 and len(sent_code(sender)) == 6
    assert uow.codes.rows[0]["code_hash"] == code_digest(SECRET, PHONE, sent_code(sender))
    assert uow.codes.rows[0]["expires_at"] == NOW + timedelta(minutes=10)


def test_unknown_number_stores_code_but_sends_nothing():
    uow, sender = FakeFieldworkUnitOfWork(workers=[]), FakeSender()
    request(uow, sender)
    assert sender.sent == [] and len(uow.codes.rows) == 1 and uow.commits == 1


@pytest.mark.parametrize("worker", [replace(WORKER, active=False), replace(WORKER, org_active=False)])
def test_inactive_worker_or_organisation_gets_nothing(worker):
    uow, sender = FakeFieldworkUnitOfWork(workers=[worker]), FakeSender()
    request(uow, sender)
    assert sender.sent == []


def test_fourth_request_in_window_rate_limited():
    uow, sender = FakeFieldworkUnitOfWork(), FakeSender()
    for minute in range(3):
        request(uow, sender, NOW + timedelta(minutes=minute))
    with pytest.raises(RateLimited) as error:
        request(uow, sender, NOW + timedelta(minutes=3))
    assert (error.value.code, error.value.message) == ("rate_limited", "Too many codes requested. Wait a few minutes.")
    request(uow, sender, NOW + timedelta(minutes=11))  # Window has moved on.


def test_right_code_signs_in_and_consumes_code():
    uow, sender = FakeFieldworkUnitOfWork(), FakeSender()
    request(uow, sender)
    token, access = verify(uow, sent_code(sender))
    assert access == WORKER and len(token) >= 40
    assert uow.codes.rows[0]["consumed_at"] == NOW
    [(worker_id, _, expires)] = uow.sessions.rows.values()
    assert worker_id == 1 and expires == NOW + timedelta(days=30)
    with pytest.raises(Unauthorized):
        verify(uow, sent_code(sender))  # A code works once.


def test_wrong_code_counts_attempt_and_commits_before_failing():
    uow, sender = FakeFieldworkUnitOfWork(), FakeSender()
    request(uow, sender)
    commits = uow.commits
    with pytest.raises(Unauthorized) as error:
        verify(uow, "000000" if sent_code(sender) != "000000" else "111111")
    assert (error.value.code, error.value.message) == ("invalid_code", "The code is wrong or has expired.")
    assert uow.codes.rows[0]["attempts"] == 1
    assert uow.commits == commits + 1


def test_after_five_wrong_tries_even_right_code_fails():
    uow, sender = FakeFieldworkUnitOfWork(), FakeSender()
    request(uow, sender)
    wrong = "000000" if sent_code(sender) != "000000" else "111111"
    for _ in range(5):
        with pytest.raises(Unauthorized):
            verify(uow, wrong)
    with pytest.raises(Unauthorized):
        verify(uow, sent_code(sender))


def test_expired_code_fails():
    uow, sender = FakeFieldworkUnitOfWork(), FakeSender()
    request(uow, sender)
    with pytest.raises(Unauthorized):
        verify(uow, sent_code(sender), NOW + timedelta(minutes=11))


def test_right_code_for_deactivated_worker_fails():
    uow, sender = FakeFieldworkUnitOfWork(), FakeSender()
    request(uow, sender)
    uow.workers.workers = [replace(WORKER, active=False)]
    with pytest.raises(Unauthorized):
        verify(uow, sent_code(sender))


def test_current_worker_and_sign_out():
    uow, sender = FakeFieldworkUnitOfWork(), FakeSender()
    request(uow, sender)
    token, _ = verify(uow, sent_code(sender))
    session_id, access = CurrentWorker(uow, FixedClock(NOW))(token)
    assert access == WORKER
    SignOut(uow)(session_id)
    with pytest.raises(Unauthorized) as error:
        CurrentWorker(uow, FixedClock(NOW))(token)
    assert error.value.message == "Sign in again."


def test_expired_session_fails():
    uow, sender = FakeFieldworkUnitOfWork(), FakeSender()
    request(uow, sender)
    token, _ = verify(uow, sent_code(sender))
    with pytest.raises(Unauthorized):
        CurrentWorker(uow, FixedClock(NOW + timedelta(days=31)))(token)
