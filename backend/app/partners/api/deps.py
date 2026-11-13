from fastapi import Depends, Request
from fastapi.security import APIKeyHeader
from sqlalchemy.orm import Session

from app.partners.application.access import AuthenticateKey, MeterRequest
from app.partners.domain.plans import Organisation
from app.partners.infrastructure.repositories import PartnersUnitOfWork
from app.shared.infrastructure.clock import SystemClock
from app.shared.infrastructure.db import get_db

api_key_header = APIKeyHeader(name="X-API-Key", auto_error=False)


def get_partners_uow(db: Session = Depends(get_db)) -> PartnersUnitOfWork:
    return PartnersUnitOfWork(db)


def require_tenant(
    request: Request,
    raw_key: str | None = Depends(api_key_header),
    uow: PartnersUnitOfWork = Depends(get_partners_uow),
) -> Organisation:
    organisation = AuthenticateKey(uow, SystemClock())(raw_key)
    # The usage middleware in main.py reads this to record the call.
    request.state.tenant_id = organisation.id
    return organisation


def metered_tenant(
    organisation: Organisation = Depends(require_tenant),
    uow: PartnersUnitOfWork = Depends(get_partners_uow),
) -> Organisation:
    MeterRequest(uow, SystemClock())(organisation)
    return organisation
