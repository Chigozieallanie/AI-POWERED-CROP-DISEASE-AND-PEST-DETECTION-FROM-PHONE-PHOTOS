"""One-time sign-in codes and session tokens. Only hashes are ever stored."""

import hashlib
import hmac
import secrets
from dataclasses import dataclass


@dataclass(frozen=True)
class SignInPolicy:
    ttl_minutes: int
    max_attempts: int
    max_per_window: int
    window_minutes: int
    session_days: int


def new_code() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def code_digest(secret: str, phone: str, code: str) -> str:
    return hmac.new(secret.encode(), f"{phone}:{code}".encode(), hashlib.sha256).hexdigest()


def codes_match(stored: str, secret: str, phone: str, code: str) -> bool:
    return hmac.compare_digest(stored, code_digest(secret, phone, code))


def token_hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def new_session_token() -> tuple[str, str]:
    """Return (token for the phone, hash for the database)."""
    token = secrets.token_urlsafe(32)
    return token, token_hash(token)
