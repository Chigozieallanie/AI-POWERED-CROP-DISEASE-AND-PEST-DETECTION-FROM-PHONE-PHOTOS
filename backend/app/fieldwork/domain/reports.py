from datetime import UTC, date, datetime, time

from app.shared.domain.errors import Invalid

EARLIEST = date(2000, 1, 1)


def report_range(start: date | None, end: date | None, today: date) -> tuple[datetime, datetime]:
    begin = datetime.combine(start or EARLIEST, time.min, UTC)
    finish = datetime.combine(end or today, time.max, UTC)
    if begin > finish:
        raise Invalid("invalid_range", "The start date is after the end date.")
    return begin, finish


def csv_cell(value: object) -> str:
    text = "" if value is None else str(value)
    # Stops spreadsheet programs from running cell contents as formulas.
    return "'" + text if text[:1] in ("=", "+", "-", "@", "\t", "\r") else text


def search_pattern(q: str) -> str:
    """A LIKE pattern for free text, with the user's own wildcards removed."""
    return f"%{q.replace('%', '').replace('_', '')}%"
