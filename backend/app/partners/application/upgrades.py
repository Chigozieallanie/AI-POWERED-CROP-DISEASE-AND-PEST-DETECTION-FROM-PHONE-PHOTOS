from collections.abc import Callable

from app.partners.application.ports import PartnersUnitOfWork
from app.partners.domain.upgrades import APPROVED, check_upgrade, decide
from app.shared.domain.clock import Clock


class RequestUpgrade:
    """An organisation asks to move to a paid plan after paying by mobile money."""

    def __init__(self, uow: PartnersUnitOfWork, normalise: Callable[[str], str]) -> None:
        self.uow = uow
        self.normalise = normalise

    def __call__(
        self, *, tenant_id: int, worker_id: int, plan_id: int, payment_reference: str, payer_phone: str
    ) -> int:
        with self.uow:
            check_upgrade(self.uow.plans.get(plan_id), self.uow.upgrades.pending_count(tenant_id))
            phone = self.normalise(payer_phone)
            new_id = self.uow.upgrades.add(
                tenant_id=tenant_id,
                requested_by=worker_id,
                plan_id=plan_id,
                payment_reference=payment_reference.strip(),
                payer_phone=phone,
            )
            self.uow.commit()
        return new_id


class DecideUpgrade:
    """Staff approve once the payment has arrived, or reject."""

    def __init__(self, uow: PartnersUnitOfWork, clock: Clock) -> None:
        self.uow = uow
        self.clock = clock

    def __call__(self, request_id: int, approve: bool) -> None:
        with self.uow:
            request = self.uow.upgrades.get(request_id)
            if request is None:
                raise ValueError("Only pending requests can be decided.")
            status = decide(request["status"], approve)
            self.uow.upgrades.decide(request_id, status, self.clock.now())
            if status == APPROVED:
                self.uow.organisations.set_plan(request["tenant_id"], request["plan_id"])
            self.uow.commit()
