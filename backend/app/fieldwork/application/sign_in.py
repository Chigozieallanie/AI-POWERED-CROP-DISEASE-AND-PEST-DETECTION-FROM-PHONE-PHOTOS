from datetime import timedelta

from app.fieldwork.application.ports import CodeSender, FieldworkUnitOfWork
from app.fieldwork.domain.access import WorkerAccess, require_signed_in
from app.fieldwork.domain.sign_in import (
    SignInPolicy,
    code_digest,
    codes_match,
    new_code,
    new_session_token,
    token_hash,
)
from app.shared.domain.clock import Clock
from app.shared.domain.errors import RateLimited, Unauthorized


def _can_sign_in(worker: WorkerAccess | None) -> bool:
    return worker is not None and worker.active and worker.org_active


class RequestSignInCode:
    def __init__(
        self, uow: FieldworkUnitOfWork, sender: CodeSender, clock: Clock, policy: SignInPolicy, secret: str
    ) -> None:
        self.uow = uow
        self.sender = sender
        self.clock = clock
        self.policy = policy
        self.secret = secret

    def __call__(self, phone: str) -> None:
        now = self.clock.now()
        with self.uow:
            recent = self.uow.codes.count_since(phone, now - timedelta(minutes=self.policy.window_minutes))
            if recent >= self.policy.max_per_window:
                raise RateLimited("rate_limited", "Too many codes requested. Wait a few minutes.")
            code = new_code()
            self.uow.codes.add(
                phone, code_digest(self.secret, phone, code), now + timedelta(minutes=self.policy.ttl_minutes), now
            )
            self.uow.commit()
            # Unknown numbers get the same response but no code, so the endpoint does not
            # reveal which phone numbers belong to workers.
            if _can_sign_in(self.uow.workers.by_phone(phone)):
                self.sender.send(phone, code)


class VerifySignInCode:
    def __init__(self, uow: FieldworkUnitOfWork, clock: Clock, policy: SignInPolicy, secret: str) -> None:
        self.uow = uow
        self.clock = clock
        self.policy = policy
        self.secret = secret

    def __call__(self, phone: str, code: str) -> tuple[str, WorkerAccess]:
        invalid = Unauthorized("invalid_code", "The code is wrong or has expired.")
        now = self.clock.now()
        with self.uow:
            otp = self.uow.codes.latest_open(phone, now)
            if otp is None or otp.attempts >= self.policy.max_attempts:
                raise invalid
            self.uow.codes.record_attempt(otp.id, otp.attempts + 1)
            worker = self.uow.workers.by_phone(phone)
            if not codes_match(otp.code_hash, self.secret, phone, code) or not _can_sign_in(worker):
                # The attempt is saved before failing, so guessing stops after max_attempts.
                self.uow.commit()
                raise invalid
            self.uow.codes.consume(otp.id, now)
            token, digest = new_session_token()
            self.uow.sessions.add(worker.worker_id, digest, now + timedelta(days=self.policy.session_days))
            self.uow.commit()
        return token, worker


class CurrentWorker:
    def __init__(self, uow: FieldworkUnitOfWork, clock: Clock) -> None:
        self.uow = uow
        self.clock = clock

    def __call__(self, token: str) -> tuple[int, WorkerAccess]:
        with self.uow:
            found = self.uow.sessions.find(token_hash(token), self.clock.now())
        if found is None:
            raise Unauthorized("not_signed_in", "Sign in again.")
        session_id, access = found
        return session_id, require_signed_in(access)


class SignOut:
    def __init__(self, uow: FieldworkUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, session_id: int) -> None:
        with self.uow:
            self.uow.sessions.delete(session_id)
            self.uow.commit()
