from typing import Annotated

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.advisory.api.schemas import AdviceOut, ClassOut, NearbyOut, PlaceOut, ReportIn
from app.advisory.application.report_place import ReportPlace
from app.advisory.infrastructure import queries
from app.advisory.infrastructure.orm import PlaceType
from app.advisory.infrastructure.repositories import AdvisoryUnitOfWork
from app.partners.api.deps import metered_tenant
from app.shared.api.rate_limit import rate_limited
from app.shared.api.schemas import CreatedOut
from app.shared.domain.errors import NotFound
from app.shared.infrastructure.db import get_db

partner_router = APIRouter(prefix="/v1", tags=["Partner API"], dependencies=[Depends(metered_tenant)])
mobile_router = APIRouter(prefix="/app/v1", tags=["Mobile app"], dependencies=[Depends(rate_limited)])


@partner_router.get("/classes", response_model=list[ClassOut])
def classes(db: Session = Depends(get_db)):
    return queries.list_classes(db)


@partner_router.get("/advice/{class_id}", response_model=AdviceOut)
def advice(class_id: str, lang: str = "en", db: Session = Depends(get_db)):
    item = queries.find_advice(db, class_id, lang)
    if item is None:
        raise NotFound("not_found", "No advice exists for that class and language.")
    return item


@partner_router.get("/places/nearby", response_model=NearbyOut)
def nearby(
    type: PlaceType,
    lat: Annotated[float, Query(ge=-90, le=90)],
    lng: Annotated[float, Query(ge=-180, le=180)],
    radius_km: Annotated[float, Query(gt=0, le=500)] = 50,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
    db: Session = Depends(get_db),
) -> NearbyOut:
    rows = queries.nearby_places(db, type, lat, lng, radius_km, limit)
    return NearbyOut(places=[PlaceOut(**row) for row in rows])


@mobile_router.post("/reports", response_model=CreatedOut, status_code=201)
def create_report(body: ReportIn, db: Session = Depends(get_db)) -> CreatedOut:
    return CreatedOut(id=ReportPlace(AdvisoryUnitOfWork(db))(body.place_id, body.message))
