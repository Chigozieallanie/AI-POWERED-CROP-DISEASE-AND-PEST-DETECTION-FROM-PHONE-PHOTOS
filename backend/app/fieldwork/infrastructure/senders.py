import logging

log = logging.getLogger("crop.otp")


class LogSender:
    """Development only: writes the code to the server log."""

    def send(self, phone: str, code: str) -> None:
        log.warning("Sign-in code for %s: %s", phone, code)
