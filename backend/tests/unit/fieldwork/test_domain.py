from dataclasses import replace
from datetime import UTC, date, datetime

import pytest

from app.fieldwork.domain.access import (
    WorkerAccess,
    require_admin,
    require_paid,
    require_signed_in,
)
from app.fieldwork.domain.phone import normalise_phone
from app.fieldwork.domain.reports import csv_cell, report_range, search_pattern
from app.fieldwork.domain.scans import first_class
from app.fieldwork.domain.sign_in import (
    code_digest,
    codes_match,
    new_code,
    new_session_token,
    token_hash,
)
from app.shared.domain.errors import Forbidden, Invalid, PaymentRequired, Unauthorized


@pytest.mark.parametrize("raw", ["0772 123 456", "772123456", "256772123456", "+256772123456", "00256772123456", "(0772)-123-456"])
def test_phone_forms_normalise(raw):
    assert normalise_phone(raw, "256") == "+256772123456"


@pytest.mark.parametrize("raw", ["12ab", "123", "+1234567890123456"])
def test_bad_phone_rejected(raw):
    with pytest.raises(Invalid) as error:
        normalise_phone(raw, "256")
    assert (error.value.code, error.value.message) == ("invalid_phone", "Enter a valid phone number.")


def test_code_is_six_digits():
    codes = {new_code() for _ in range(50)}
    assert all(len(c) == 6 and c.isdigit() for c in codes) and len(codes) > 1


def test_digest_depends_on_phone_and_secret():
    assert code_digest("s", "+256772123456", "123456") != code_digest("s", "+256772123457", "123456")
    assert code_digest("s", "+256772123456", "123456") != code_digest("t", "+256772123456", "123456")


def test_codes_match():
    stored = code_digest("s", "+256772123456", "123456")
    assert codes_match(stored, "s", "+256772123456", "123456")
    assert not codes_match(stored, "s", "+256772123456", "654321")


def test_session_token_hash():
    token, digest = new_session_token()
    assert len(token) >= 40 and digest == token_hash(token)


ADMIN = WorkerAccess(
    worker_id=1, tenant_id=7, name="Amina", phone="+256772123456", role="admin", active=True,
    organisation="Acme Agri", org_active=True, plan="starter", worker_tools=True,
)


@pytest.mark.parametrize("access", [None, replace(ADMIN, active=False), replace(ADMIN, org_active=False)])
def test_not_signed_in(access):
    with pytest.raises(Unauthorized) as error:
        require_signed_in(access)
    assert (error.value.code, error.value.message) == ("not_signed_in", "Sign in again.")


def test_free_plan_needs_upgrade():
    with pytest.raises(PaymentRequired) as error:
        require_paid(replace(ADMIN, worker_tools=False))
    assert error.value.code == "plan_required"
    assert error.value.message == "Farmer records need a paid plan. Ask your admin to upgrade."


def test_worker_is_not_admin():
    with pytest.raises(Forbidden) as error:
        require_admin(replace(ADMIN, role="worker"))
    assert (error.value.code, error.value.message) == ("admin_only", "Only your organisation's admin can do this.")


def test_admin_passes_every_check():
    assert require_admin(require_paid(require_signed_in(ADMIN))) is ADMIN


def test_free_plan_admin_needs_upgrade_before_role_check():
    with pytest.raises(PaymentRequired):
        require_admin(replace(ADMIN, worker_tools=False))


def test_first_class():
    assert first_class([{"class_id": "maize_rust"}, {"class_id": "fall_armyworm"}]) == "maize_rust"
    assert first_class([]) is None


def test_report_range_defaults():
    begin, finish = report_range(None, None, date(2026, 11, 13))
    assert begin == datetime(2000, 1, 1, tzinfo=UTC)
    assert finish.date() == date(2026, 11, 13) and finish.hour == 23 and finish.tzinfo == UTC


def test_report_range_start_after_end():
    with pytest.raises(Invalid) as error:
        report_range(date(2026, 11, 2), date(2026, 11, 1), date(2026, 11, 13))
    assert (error.value.code, error.value.message) == ("invalid_range", "The start date is after the end date.")


@pytest.mark.parametrize("value, cell", [("=SUM(A1)", "'=SUM(A1)"), ("+1", "'+1"), ("-1", "'-1"), ("@x", "'@x"), ("\tx", "'\tx"), (None, ""), ("Kasubi", "Kasubi"), (3, "3")])
def test_csv_cell(value, cell):
    assert csv_cell(value) == cell


def test_search_pattern_strips_wildcards():
    assert search_pattern("a%b_c") == "%abc%"
