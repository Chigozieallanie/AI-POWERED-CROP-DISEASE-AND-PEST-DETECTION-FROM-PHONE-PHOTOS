from datetime import date, datetime

from pydantic import BaseModel, ConfigDict, Field


class ClassOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    crop: str
    kind: str
    name: str
    technical_name: str | None
    referral_type: str | None


class AdviceOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    class_id: str
    language: str
    steps_now: list[str]
    prevention: list[str]
    do_not: list[str]
    safety: list[str]
    review_status: str
    reviewer: str | None
    reviewed_at: datetime | None


class PlaceOut(BaseModel):
    id: int
    type: str
    name: str
    phone: str | None
    latitude: float
    longitude: float
    district: str
    landmark: str | None
    hours: str | None
    stocks: str | None
    certified: bool
    last_checked: date | None
    is_sample: bool
    distance_km: float


class NearbyOut(BaseModel):
    places: list[PlaceOut]


class ReportIn(BaseModel):
    place_id: int
    message: str = Field(min_length=3, max_length=2000)
