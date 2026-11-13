"""Adapters that connect one area to another. Only outer layers import this module."""

from sqlalchemy.orm import Session

from app.fieldwork.application.ports import OrganisationStatus
from app.partners.infrastructure.orm import Tenant
from app.partners.infrastructure.repositories import plan_terms


class PartnerOrganisations:
    """Fieldwork's view of an organisation, read from the partners area."""

    def __init__(self, session: Session) -> None:
        self.session = session

    def status(self, tenant_id: int) -> OrganisationStatus | None:
        tenant = self.session.get(Tenant, tenant_id)
        if tenant is None:
            return None
        plan = plan_terms(tenant.plan)
        return OrganisationStatus(name=tenant.name, active=tenant.is_active, plan=plan.name, worker_tools=plan.worker_tools)
