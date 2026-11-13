import threading
import time

from fastapi import Request

from app.shared.domain.errors import RateLimited


class IpRateLimiter:
    """Per-minute limiter held in memory. It assumes one server process."""

    def __init__(self, limit: int) -> None:
        self.limit = limit
        self._hits: dict[str, tuple[int, int]] = {}
        self._lock = threading.Lock()

    def allow(self, ip: str) -> bool:
        minute = int(time.time() // 60)
        with self._lock:
            if len(self._hits) > 10_000:
                self._hits = {k: v for k, v in self._hits.items() if v[0] == minute}
            seen_minute, count = self._hits.get(ip, (minute, 0))
            if seen_minute != minute:
                count = 0
            if count >= self.limit:
                return False
            self._hits[ip] = (minute, count + 1)
            return True


def client_ip(request: Request) -> str:
    return request.client.host if request.client else "unknown"


def rate_limited(request: Request) -> None:
    """Router dependency for the phone app's routes."""
    if not request.app.state.app_limiter.allow(client_ip(request)):
        raise RateLimited("rate_limited", "Too many requests this minute.")
