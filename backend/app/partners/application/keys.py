from typing import Protocol

from app.partners.domain.keys import new_key
from app.shared.domain.unit_of_work import UnitOfWork


class TenantRepository(Protocol):
    def id_by_slug(self, slug: str) -> int | None: ...

    def plan_id_by_name(self, name: str) -> int | None: ...

    def add(self, name: str, slug: str, plan_id: int) -> int: ...


class KeyStore(Protocol):
    def add(self, tenant_id: int, key_hash: str, prefix: str) -> None: ...


class KeysUnitOfWork(UnitOfWork, Protocol):
    tenants: TenantRepository
    keys: KeyStore


class IssueKey:
    """Creates an API key, and the organisation if it is new. Returns the raw key once."""

    def __init__(self, uow: KeysUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, slug: str, name: str | None, plan_name: str) -> str:
        with self.uow:
            tenant_id = self.uow.tenants.id_by_slug(slug)
            if tenant_id is None:
                plan_id = self.uow.tenants.plan_id_by_name(plan_name)
                if plan_id is None:
                    raise ValueError(f"Unknown plan: {plan_name}")
                tenant_id = self.uow.tenants.add(name or slug, slug, plan_id)
            raw_key, prefix, key_hash = new_key()
            self.uow.keys.add(tenant_id, key_hash, prefix)
            self.uow.commit()
        return raw_key


class IssueKeyForTenant:
    """Staff generate a key for an existing organisation in the admin site."""

    def __init__(self, uow: KeysUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, tenant_id: int) -> str:
        with self.uow:
            raw_key, prefix, key_hash = new_key()
            self.uow.keys.add(tenant_id, key_hash, prefix)
            self.uow.commit()
        return raw_key
