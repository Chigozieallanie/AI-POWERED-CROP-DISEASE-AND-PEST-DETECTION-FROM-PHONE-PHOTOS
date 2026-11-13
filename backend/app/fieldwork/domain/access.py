from dataclasses import dataclass

from app.shared.domain.errors import Forbidden, PaymentRequired, Unauthorized

ADMIN_ROLE = "admin"


@dataclass(frozen=True)
class WorkerAccess:
    """What sign-in and permission checks need to know about a worker."""

    worker_id: int
    tenant_id: int
    name: str
    phone: str
    role: str
    active: bool
    organisation: str
    org_active: bool
    plan: str
    worker_tools: bool


def require_signed_in(access: WorkerAccess | None) -> WorkerAccess:
    if access is None or not access.active or not access.org_active:
        raise Unauthorized("not_signed_in", "Sign in again.")
    return access


def require_paid(access: WorkerAccess) -> WorkerAccess:
    if not access.worker_tools:
        raise PaymentRequired("plan_required", "Farmer records need a paid plan. Ask your admin to upgrade.")
    return access


def require_admin(access: WorkerAccess) -> WorkerAccess:
    require_paid(access)
    if access.role != ADMIN_ROLE:
        raise Forbidden("admin_only", "Only your organisation's admin can do this.")
    return access
