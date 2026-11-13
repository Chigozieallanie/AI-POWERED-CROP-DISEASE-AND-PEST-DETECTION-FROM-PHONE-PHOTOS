from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field


class UsageOut(BaseModel):
    plan: str
    period: str
    used: int
    monthly_quota: int
    remaining: int


class TenantConfigOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    name: str
    slug: str
    logo_url: str | None
    primary_color: str | None
    support_phone: str | None


class PlanOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    price_ugx: int
    monthly_quota: int
    features: dict


class UpgradeIn(BaseModel):
    plan_id: int
    payment_reference: str = Field(min_length=4, max_length=100)
    payer_phone: str = Field(min_length=7, max_length=20)


class UpgradeOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    plan_id: int
    payment_reference: str
    payer_phone: str
    status: str
    staff_note: str | None
    created_at: datetime
