from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.fieldwork.application.ports import CodeSender
from app.fieldwork.application.sign_in import CurrentWorker
from app.fieldwork.domain.access import WorkerAccess, require_admin, require_paid
from app.fieldwork.domain.phone import normalise_phone
from app.fieldwork.domain.sign_in import SignInPolicy
from app.fieldwork.infrastructure.repositories import FieldworkUnitOfWork
from app.fieldwork.infrastructure.senders import LogSender
from app.shared.domain.errors import Unauthorized, Unavailable
from app.shared.infrastructure.clock import SystemClock
from app.shared.infrastructure.config import Settings, get_settings
from app.shared.infrastructure.db import get_db
from app.wiring import PartnerOrganisations

bearer = HTTPBearer(auto_error=False)


def get_sender(settings: Settings = Depends(get_settings)) -> CodeSender:
    if settings.otp_sender == "log":
        return LogSender()
    raise Unavailable("sign_in_unavailable", "Sign-in codes cannot be sent right now.")


def get_fieldwork_uow(db: Session = Depends(get_db)) -> FieldworkUnitOfWork:
    return FieldworkUnitOfWork(db, PartnerOrganisations(db))


def sign_in_policy(settings: Settings = Depends(get_settings)) -> SignInPolicy:
    return SignInPolicy(
        ttl_minutes=settings.otp_ttl_minutes,
        max_attempts=settings.otp_max_attempts,
        max_per_window=settings.otp_max_per_window,
        window_minutes=settings.otp_window_minutes,
        session_days=settings.session_days,
    )


def phone_normaliser(settings: Settings = Depends(get_settings)):
    return lambda raw: normalise_phone(raw, settings.default_country_code)


def current_session(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer),
    uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow),
) -> tuple[int, WorkerAccess]:
    if credentials is None:
        raise Unauthorized("not_signed_in", "Sign in first.")
    return CurrentWorker(uow, SystemClock())(credentials.credentials)


def current_worker(session: tuple[int, WorkerAccess] = Depends(current_session)) -> WorkerAccess:
    return session[1]


def paid_worker(worker: WorkerAccess = Depends(current_worker)) -> WorkerAccess:
    return require_paid(worker)


def admin_worker(worker: WorkerAccess = Depends(current_worker)) -> WorkerAccess:
    return require_admin(worker)
