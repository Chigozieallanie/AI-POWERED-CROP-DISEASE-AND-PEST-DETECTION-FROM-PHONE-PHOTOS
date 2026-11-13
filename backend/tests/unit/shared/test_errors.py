import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.shared.api.errors import install_error_handlers
from app.shared.domain.errors import (
    Conflict,
    DomainError,
    Forbidden,
    Invalid,
    NotFound,
    PaymentRequired,
    RateLimited,
    Unauthorized,
    Unavailable,
)


def _client_raising(error: DomainError) -> TestClient:
    app = FastAPI()
    install_error_handlers(app)

    @app.get("/boom")
    def boom() -> None:
        raise error

    return TestClient(app)


@pytest.mark.parametrize(
    "error, status",
    [
        (NotFound("not_found", "x"), 404),
        (Invalid("invalid_phone", "x"), 422),
        (Unauthorized("invalid_code", "x"), 401),
        (PaymentRequired("plan_required", "x"), 402),
        (Forbidden("admin_only", "x"), 403),
        (Conflict("already_pending", "x"), 409),
        (Unavailable("model_unavailable", "x"), 503),
    ],
)
def test_domain_error_maps_to_status_and_body(error, status):
    response = _client_raising(error).get("/boom")
    assert response.status_code == status
    assert response.json() == {"error": {"code": error.code, "message": "x"}}


def test_rate_limited_sets_retry_after():
    response = _client_raising(RateLimited("rate_limited", "x", retry_after=17)).get("/boom")
    assert response.status_code == 429
    assert response.headers["Retry-After"] == "17"


def test_rate_limited_without_retry_after_has_no_header():
    response = _client_raising(RateLimited("quota_exceeded", "x")).get("/boom")
    assert response.status_code == 429
    assert "Retry-After" not in response.headers


def test_unmapped_domain_error_is_server_error():
    client = TestClient(_client_raising(DomainError("oops", "x")).app, raise_server_exceptions=False)
    response = client.get("/boom")
    assert response.status_code == 500
    assert response.json() == {"error": {"code": "oops", "message": "x"}}
