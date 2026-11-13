from app.partners.application.ports import PartnersUnitOfWork
from app.partners.domain.keys import hash_key
from app.partners.domain.metering import minute_bucket, month_bucket, retry_after
from app.partners.domain.plans import Organisation
from app.shared.domain.clock import Clock
from app.shared.domain.errors import RateLimited, Unauthorized


class AuthenticateKey:
    def __init__(self, uow: PartnersUnitOfWork, clock: Clock) -> None:
        self.uow = uow
        self.clock = clock

    def __call__(self, raw_key: str | None) -> Organisation:
        invalid = Unauthorized("invalid_api_key", "Send a valid key in the X-API-Key header.")
        if raw_key is None:
            raise invalid
        key_hash = hash_key(raw_key)
        with self.uow:
            organisation = self.uow.keys.find_active(key_hash)
            if organisation is None or not organisation.active:
                raise invalid
            self.uow.keys.touch(key_hash, self.clock.now())
            self.uow.commit()
        return organisation


class MeterRequest:
    """Counts one call against the minute rate limit and the monthly quota.

    A rejected call still commits, so cleanup of old minute counters is kept.
    """

    def __init__(self, uow: PartnersUnitOfWork, clock: Clock) -> None:
        self.uow = uow
        self.clock = clock

    def __call__(self, organisation: Organisation) -> None:
        now = self.clock.now()
        minute = minute_bucket(now)
        plan = organisation.plan
        with self.uow:
            used = self.uow.counters.consume(organisation.id, minute, plan.rate_limit_per_minute)
            if used is None:
                self.uow.commit()
                raise RateLimited("rate_limited", "Too many requests this minute.", retry_after(now))
            if used == 1:
                self.uow.counters.drop_old_minutes(organisation.id, minute)
            if self.uow.counters.consume(organisation.id, month_bucket(now), plan.monthly_quota) is None:
                self.uow.commit()
                raise RateLimited("quota_exceeded", "This plan's monthly quota is used up.")
            self.uow.commit()


class UsageThisMonth:
    def __init__(self, uow: PartnersUnitOfWork, clock: Clock) -> None:
        self.uow = uow
        self.clock = clock

    def __call__(self, organisation: Organisation) -> dict:
        bucket = month_bucket(self.clock.now())
        with self.uow:
            used = self.uow.counters.count(organisation.id, bucket)
        quota = organisation.plan.monthly_quota
        return {
            "plan": organisation.plan.name,
            "period": bucket.removeprefix("month:"),
            "used": used,
            "monthly_quota": quota,
            "remaining": max(quota - used, 0),
        }
