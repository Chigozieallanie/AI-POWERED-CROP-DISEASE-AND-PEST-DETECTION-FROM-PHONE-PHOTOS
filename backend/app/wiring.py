"""Adapters that connect one area to another. Only outer layers import this module."""

import json

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.advisory.infrastructure.orm import Advice, Place, ProblemClass, ReviewStatus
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


class AdvisoryContent:
    """The distribution area's content source, read from the advisory tables."""

    def __init__(self, session: Session) -> None:
        self.session = session
        self._classes = list(session.scalars(select(ProblemClass)))
        self._advice = list(session.scalars(select(Advice)))
        self._places = list(session.scalars(select(Place)))

    def is_demo(self) -> bool:
        return any(a.review_status != ReviewStatus.reviewed for a in self._advice) or any(
            p.is_sample for p in self._places
        )

    def classes(self) -> list[tuple]:
        return [
            (c.id, c.crop.value, c.kind.value, c.name, c.technical_name,
             c.referral_type.value if c.referral_type else None)
            for c in self._classes
        ]

    def advice(self) -> list[tuple]:
        return [
            (a.class_id, a.language, json.dumps(a.steps_now), json.dumps(a.prevention),
             json.dumps(a.do_not), json.dumps(a.safety), a.review_status.value, a.reviewer,
             a.reviewed_at.isoformat() if a.reviewed_at else None)
            for a in self._advice
        ]

    def places(self) -> list[tuple]:
        return [
            (p.id, p.type.value, p.name, p.phone, p.latitude, p.longitude, p.district,
             p.landmark, p.hours, p.stocks, int(p.certified),
             p.last_checked.isoformat() if p.last_checked else None, p.source, int(p.is_sample))
            for p in self._places
        ]
