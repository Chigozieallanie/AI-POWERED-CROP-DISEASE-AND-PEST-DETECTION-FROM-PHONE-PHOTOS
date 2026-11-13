"""Errors raised by business rules. The API layer turns each kind into an HTTP status."""


class DomainError(Exception):
    def __init__(self, code: str, message: str) -> None:
        super().__init__(message)
        self.code = code
        self.message = message


class NotFound(DomainError):
    pass


class Invalid(DomainError):
    pass


class Unauthorized(DomainError):
    pass


class PaymentRequired(DomainError):
    pass


class Forbidden(DomainError):
    pass


class Conflict(DomainError):
    pass


class Unavailable(DomainError):
    pass


class RateLimited(DomainError):
    def __init__(self, code: str, message: str, retry_after: int | None = None) -> None:
        super().__init__(code, message)
        self.retry_after = retry_after
