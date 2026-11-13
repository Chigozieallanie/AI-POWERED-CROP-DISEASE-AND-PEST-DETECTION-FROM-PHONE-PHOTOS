"""Paid tier: worker sign-in, farmer records, scan sync and reports."""

import csv
import io
from datetime import UTC, date, datetime
from typing import Annotated

from fastapi import APIRouter, Depends, Query, Response
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session

from app.fieldwork.api.deps import (
    admin_worker,
    current_session,
    current_worker,
    get_fieldwork_uow,
    get_sender,
    paid_worker,
    phone_normaliser,
    sign_in_policy,
)
from app.fieldwork.api.schemas import (
    FarmerIn,
    FarmerOut,
    MeOut,
    PhoneIn,
    ScanIn,
    ScanOut,
    SignedInOut,
    VerifyIn,
)
from app.fieldwork.application.farmers import DeleteFarmer, GetFarmer, SaveFarmer
from app.fieldwork.application.ports import CodeSender, FarmerData, ScanRecord
from app.fieldwork.application.scans import SyncScan
from app.fieldwork.application.sign_in import (
    RequestSignInCode,
    SignOut,
    VerifySignInCode,
)
from app.fieldwork.domain.access import WorkerAccess
from app.fieldwork.domain.reports import csv_cell, report_range
from app.fieldwork.domain.scans import first_class
from app.fieldwork.domain.sign_in import SignInPolicy
from app.fieldwork.infrastructure import queries
from app.fieldwork.infrastructure.repositories import FieldworkUnitOfWork
from app.shared.api.rate_limit import rate_limited
from app.shared.infrastructure.clock import SystemClock
from app.shared.infrastructure.config import Settings, get_settings
from app.shared.infrastructure.db import get_db

router = APIRouter(prefix="/app/v1", tags=["Paid tier"], dependencies=[Depends(rate_limited)])

CSV_HEADER = ["scanned_at", "farmer", "village", "district", "crop", "verdict", "problem", "model_version"]


def _me(worker: WorkerAccess) -> dict:
    return {
        "worker": {"id": worker.worker_id, "name": worker.name, "phone": worker.phone, "role": worker.role},
        "organisation": worker.organisation,
        "plan": worker.plan,
        "worker_tools": worker.worker_tools,
    }


# Sign-in -------------------------------------------------------------------


@router.post("/auth/request-code", status_code=202)
def auth_request_code(
    body: PhoneIn,
    uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow),
    settings: Settings = Depends(get_settings),
    policy: SignInPolicy = Depends(sign_in_policy),
    normalise=Depends(phone_normaliser),
    sender: CodeSender = Depends(get_sender),
) -> dict:
    RequestSignInCode(uow, sender, SystemClock(), policy, settings.session_secret)(normalise(body.phone))
    return {"message": "If this number belongs to a worker, a code has been sent."}


@router.post("/auth/verify", response_model=SignedInOut)
def auth_verify(
    body: VerifyIn,
    uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow),
    settings: Settings = Depends(get_settings),
    policy: SignInPolicy = Depends(sign_in_policy),
    normalise=Depends(phone_normaliser),
) -> dict:
    verify = VerifySignInCode(uow, SystemClock(), policy, settings.session_secret)
    token, worker = verify(normalise(body.phone), body.code)
    return {"token": token, **_me(worker)}


@router.post("/auth/sign-out", status_code=204)
def auth_sign_out(
    session: tuple[int, WorkerAccess] = Depends(current_session),
    uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow),
) -> Response:
    SignOut(uow)(session[0])
    return Response(status_code=204)


@router.get("/me", response_model=MeOut)
def me(worker: WorkerAccess = Depends(current_worker)) -> dict:
    return _me(worker)


# Farmers ---------------------------------------------------------------------


def _data(body: FarmerIn) -> FarmerData:
    return FarmerData(**body.model_dump())


@router.get("/farmers", response_model=list[FarmerOut])
def list_farmers(
    q: Annotated[str | None, Query(max_length=100)] = None,
    limit: Annotated[int, Query(ge=1, le=200)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
    worker: WorkerAccess = Depends(paid_worker),
    db: Session = Depends(get_db),
):
    return queries.list_farmers(db, worker.tenant_id, q, limit, offset)


@router.post("/farmers", response_model=FarmerOut, status_code=201)
def create_farmer(
    body: FarmerIn,
    worker: WorkerAccess = Depends(paid_worker),
    uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow),
    normalise=Depends(phone_normaliser),
):
    return SaveFarmer(uow, normalise)(worker, _data(body))


@router.get("/farmers/{farmer_id}", response_model=FarmerOut)
def get_farmer(
    farmer_id: int, worker: WorkerAccess = Depends(paid_worker), uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow)
):
    return GetFarmer(uow)(worker, farmer_id)


@router.put("/farmers/{farmer_id}", response_model=FarmerOut)
def update_farmer(
    farmer_id: int,
    body: FarmerIn,
    worker: WorkerAccess = Depends(paid_worker),
    uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow),
    normalise=Depends(phone_normaliser),
):
    return SaveFarmer(uow, normalise)(worker, _data(body), farmer_id)


@router.delete("/farmers/{farmer_id}", status_code=204)
def delete_farmer(
    farmer_id: int, worker: WorkerAccess = Depends(admin_worker), uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow)
) -> Response:
    DeleteFarmer(uow)(worker, farmer_id)
    return Response(status_code=204)


# Scans -----------------------------------------------------------------------


@router.post("/farmers/{farmer_id}/scans", response_model=ScanOut)
def sync_scan(
    farmer_id: int,
    body: ScanIn,
    response: Response,
    worker: WorkerAccess = Depends(paid_worker),
    uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow),
):
    findings = [f.model_dump() for f in body.findings]
    incoming = ScanRecord(
        id=None, tenant_id=worker.tenant_id, farmer_id=farmer_id, worker_id=worker.worker_id,
        client_id=body.client_id, crop=body.crop, verdict=body.verdict, primary_class=first_class(findings),
        findings=findings, model_version=body.model_version, scanned_at=body.scanned_at,
    )
    stored, created = SyncScan(uow)(worker, farmer_id, incoming)
    response.status_code = 201 if created else 200
    return stored


@router.get("/farmers/{farmer_id}/scans", response_model=list[ScanOut])
def list_scans(
    farmer_id: int,
    worker: WorkerAccess = Depends(paid_worker),
    uow: FieldworkUnitOfWork = Depends(get_fieldwork_uow),
    db: Session = Depends(get_db),
):
    farmer = GetFarmer(uow)(worker, farmer_id)
    return queries.list_scans(db, farmer.id)


# Reports ---------------------------------------------------------------------


def _today() -> date:
    return datetime.now(UTC).date()


@router.get("/reports/summary")
def report_summary(
    start: date | None = None,
    end: date | None = None,
    worker: WorkerAccess = Depends(paid_worker),
    db: Session = Depends(get_db),
) -> dict:
    begin, finish = report_range(start, end, _today())
    return queries.report_summary(db, worker.tenant_id, begin, finish)


@router.get("/reports/export.csv")
def report_export(
    start: date | None = None,
    end: date | None = None,
    worker: WorkerAccess = Depends(admin_worker),
    db: Session = Depends(get_db),
) -> StreamingResponse:
    begin, finish = report_range(start, end, _today())
    out = io.StringIO()
    writer = csv.writer(out)
    writer.writerow(CSV_HEADER)
    for row in queries.export_rows(db, worker.tenant_id, begin, finish):
        writer.writerow([csv_cell(value) for value in row])
    filename = f"scans-{begin.date()}-to-{finish.date()}.csv"
    return StreamingResponse(
        iter([out.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": f'attachment; filename="{filename}"', "Cache-Control": "no-store"},
    )
