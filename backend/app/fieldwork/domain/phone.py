import re

from app.shared.domain.errors import Invalid


def normalise_phone(raw: str, country_code: str) -> str:
    """Return +<country><number>. Accepts 0772..., 772..., 256772... and +256772..."""
    digits = re.sub(r"[\s\-()]", "", raw)
    if digits.startswith("+"):
        digits = digits[1:]
    elif digits.startswith("00"):
        digits = digits[2:]
    elif digits.startswith("0"):
        digits = country_code + digits[1:]
    elif not digits.startswith(country_code):
        digits = country_code + digits
    if not digits.isdigit() or not 10 <= len(digits) <= 15:
        raise Invalid("invalid_phone", "Enter a valid phone number.")
    return "+" + digits
