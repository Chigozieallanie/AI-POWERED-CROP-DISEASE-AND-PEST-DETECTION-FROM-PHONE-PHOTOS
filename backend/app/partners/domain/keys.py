import hashlib
import secrets


def hash_key(raw_key: str) -> str:
    # Keys carry 256 bits of randomness, so a plain fast hash is appropriate.
    return hashlib.sha256(raw_key.encode()).hexdigest()


def new_key() -> tuple[str, str, str]:
    """Return (raw key, prefix, hash). The raw key is shown once and never stored."""
    prefix = secrets.token_hex(4)
    raw_key = f"ck_{prefix}_{secrets.token_urlsafe(32)}"
    return raw_key, prefix, hash_key(raw_key)
