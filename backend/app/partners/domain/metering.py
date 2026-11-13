from datetime import datetime


def month_bucket(now: datetime) -> str:
    return f"month:{now:%Y-%m}"


def minute_bucket(now: datetime) -> str:
    return f"minute:{now:%Y-%m-%dT%H:%M}"


def retry_after(now: datetime) -> int:
    """Seconds until the next minute starts."""
    return 60 - now.second
