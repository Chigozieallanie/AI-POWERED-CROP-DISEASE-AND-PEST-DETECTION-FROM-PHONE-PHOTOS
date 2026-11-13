from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.partners.api.deps import get_partners_uow, require_tenant
from app.partners.api.schemas import PlanOut, TenantConfigOut, UpgradeIn, UpgradeOut, UsageOut
from app.partners.application.access import UsageThisMonth
from app.partners.application.upgrades import RequestUpgrade
from app.partners.domain.plans import Organisation
from app.partners.infrastructure import queries
from app.partners.infrastructure.repositories import PartnersUnitOfWork
from app.shared.api.rate_limit import rate_limited
from app.shared.domain.errors import NotFound
from app.shared.infrastructure.clock import SystemClock
from app.shared.infrastructure.config import Settings, get_settings
from app.shared.infrastructure.db import get_db
from app.workers_auth import current_worker, normalise_phone

partner_router = APIRouter(prefix="/v1", tags=["Partner API"])
mobile_router = APIRouter(prefix="/app/v1", tags=["Mobile app"], dependencies=[Depends(rate_limited)])
paid_router = APIRouter(prefix="/app/v1", tags=["Paid tier"], dependencies=[Depends(rate_limited)])


@partner_router.get("/usage", response_model=UsageOut)
def usage(
    organisation: Organisation = Depends(require_tenant),
    uow: PartnersUnitOfWork = Depends(get_partners_uow),
) -> dict:
    return UsageThisMonth(uow, SystemClock())(organisation)


@mobile_router.get("/tenants/{slug}/config", response_model=TenantConfigOut)
def tenant_config(slug: str, db: Session = Depends(get_db)):
    tenant = queries.active_tenant_by_slug(db, slug)
    if tenant is None:
        raise NotFound("not_found", "That organisation does not exist.")
    return tenant


@paid_router.get("/plans", response_model=list[PlanOut])
def plans(db: Session = Depends(get_db)):
    return queries.list_plans(db)


@paid_router.post("/upgrade-requests", response_model=UpgradeOut, status_code=201)
def create_upgrade(
    body: UpgradeIn,
    worker=Depends(current_worker),
    uow: PartnersUnitOfWork = Depends(get_partners_uow),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
):
    request_upgrade = RequestUpgrade(uow, lambda phone: normalise_phone(phone, settings.default_country_code))
    new_id = request_upgrade(
        tenant_id=worker.tenant_id,
        worker_id=worker.id,
        plan_id=body.plan_id,
        payment_reference=body.payment_reference,
        payer_phone=body.payer_phone,
    )
    return queries.upgrade_request(db, new_id)


@paid_router.get("/upgrade-requests", response_model=list[UpgradeOut])
def list_upgrades(worker=Depends(current_worker), db: Session = Depends(get_db)):
    return queries.upgrade_requests(db, worker.tenant_id)
