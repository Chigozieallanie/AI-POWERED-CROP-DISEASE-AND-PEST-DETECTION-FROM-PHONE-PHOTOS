def first_class(findings: list[dict]) -> str | None:
    """The scan's main problem: the first finding, which the app sorts by strength."""
    return findings[0]["class_id"] if findings else None


class DuplicateScan(Exception):
    """The same scan (organisation and client_id) is already stored."""
