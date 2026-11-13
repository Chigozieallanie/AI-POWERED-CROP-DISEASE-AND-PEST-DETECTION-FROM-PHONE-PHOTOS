from app.partners.domain.plans import PlanTerms
from app.shared.domain.errors import Conflict, Invalid

PENDING, APPROVED, REJECTED = "pending", "approved", "rejected"


def check_upgrade(plan: PlanTerms | None, pending_count: int) -> None:
    if plan is None or not plan.is_paid:
        raise Invalid("invalid_plan", "Choose a paid plan.")
    if pending_count:
        raise Conflict("already_pending", "An upgrade request is already waiting for staff.")


def decide(status: str, approve: bool) -> str:
    if status != PENDING:
        raise ValueError("Only pending requests can be decided.")
    return APPROVED if approve else REJECTED
