import pytest

from app.partners.application.keys import IssueKey
from app.partners.domain.keys import hash_key

from .fakes import FakePartnersUnitOfWork


class FakeTenants:
    def __init__(self) -> None:
        self.rows: dict[str, dict] = {}

    def id_by_slug(self, slug: str) -> int | None:
        row = self.rows.get(slug)
        return row["id"] if row else None

    def plan_id_by_name(self, name: str) -> int | None:
        return {"free": 1, "starter": 2}.get(name)

    def add(self, name: str, slug: str, plan_id: int) -> int:
        self.rows[slug] = {"id": len(self.rows) + 10, "name": name, "plan_id": plan_id}
        return self.rows[slug]["id"]


class FakeKeyStore:
    def __init__(self) -> None:
        self.rows: list[tuple] = []

    def add(self, tenant_id: int, key_hash: str, prefix: str) -> None:
        self.rows.append((tenant_id, key_hash, prefix))


def uow():
    u = FakePartnersUnitOfWork()
    u.tenants = FakeTenants()
    u.keys = FakeKeyStore()
    return u


def test_new_organisation_created_with_key():
    u = uow()
    raw = IssueKey(u)("acme", "Acme Agri", "starter")
    assert u.tenants.rows["acme"] == {"id": 10, "name": "Acme Agri", "plan_id": 2}
    assert u.keys.rows == [(10, hash_key(raw), raw.split("_")[1])]
    assert u.commits == 1


def test_existing_organisation_gets_another_key():
    u = uow()
    IssueKey(u)("acme", None, "starter")
    IssueKey(u)("acme", None, "free")
    assert [row[0] for row in u.keys.rows] == [10, 10] and u.tenants.rows["acme"]["name"] == "acme"


def test_unknown_plan_rejected():
    with pytest.raises(ValueError, match="Unknown plan: gold"):
        IssueKey(uow())("acme", None, "gold")
