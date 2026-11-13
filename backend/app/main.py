import time
from collections.abc import Awaitable, Callable

from fastapi import Depends, FastAPI, Request, Response
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.orm import Session

import app.orm  # noqa: F401  Loads every table so cross-area relationships resolve.
from app.admin import install_admin
from app.advisory.api import routes as advisory_routes
from app.diagnosis.api import routes as diagnosis_routes
from app.diagnosis.infrastructure.models import ModelRegistry
from app.distribution.api import routes as distribution_routes
from app.fieldwork.api import routes as fieldwork_routes
from app.partners.api import routes as partner_routes
from app.partners.application.usage_events import RecordUsage
from app.partners.infrastructure.repositories import PartnersUnitOfWork
from app.shared.api.errors import install_error_handlers
from app.shared.api.rate_limit import IpRateLimiter
from app.shared.infrastructure.config import get_settings
from app.shared.infrastructure.db import SessionLocal, get_db

UPLOAD_PATHS = ("/v1/diagnose", "/app/v1/contributions")


def _record_usage(tenant_id: int, endpoint: str, status: int, latency_ms: int) -> None:
    with SessionLocal() as db:
        RecordUsage(PartnersUnitOfWork(db))(tenant_id, endpoint, status, latency_ms)


def create_app(registry: ModelRegistry | None = None) -> FastAPI:
    settings = get_settings()
    app = FastAPI(title="Crop Disease and Pest API", version="1.0.0")
    app.state.models = registry or ModelRegistry.from_directory(settings.model_dir)
    app.state.app_limiter = IpRateLimiter(settings.app_rate_limit_per_minute)
    install_error_handlers(app)

    @app.middleware("http")
    async def guard_and_meter(
        request: Request, call_next: Callable[[Request], Awaitable[Response]]
    ) -> Response:
        length = request.headers.get("content-length", "")
        if (
            request.url.path in UPLOAD_PATHS
            and length.isdigit()
            and int(length) > settings.max_request_bytes
        ):
            return JSONResponse(
                {"error": {"code": "too_large", "message": "The upload is too large."}}, 413
            )

        started = time.perf_counter()
        response = await call_next(request)
        tenant_id = getattr(request.state, "tenant_id", None)
        route = request.scope.get("route")
        if tenant_id is not None and route is not None:
            # The route template is logged, so query values such as coordinates never are.
            await run_in_threadpool(
                _record_usage,
                tenant_id,
                route.path,
                response.status_code,
                int((time.perf_counter() - started) * 1000),
            )
        return response

    app.include_router(diagnosis_routes.partner_router)
    app.include_router(advisory_routes.partner_router)
    app.include_router(partner_routes.partner_router)
    app.include_router(distribution_routes.router)
    app.include_router(advisory_routes.mobile_router)
    app.include_router(partner_routes.mobile_router)
    app.include_router(diagnosis_routes.app_router)
    app.include_router(fieldwork_routes.router)
    app.include_router(partner_routes.paid_router)

    @app.get("/healthz", tags=["Operations"])
    def healthz(request: Request, db: Session = Depends(get_db)) -> dict:
        db.execute(text("SELECT 1"))
        return {"status": "ok", "models": sorted(request.app.state.models.models)}

    install_admin(app, settings)
    return app
