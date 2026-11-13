from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field

from app.shared.domain.crop import Crop

VERDICTS = r"^(problem_found|weak_evidence|healthy|not_sure)$"


class PhoneIn(BaseModel):
    phone: str = Field(min_length=7, max_length=20)


class VerifyIn(PhoneIn):
    code: str = Field(pattern=r"^\d{6}$")


class WorkerOut(BaseModel):
    id: int
    name: str
    phone: str
    role: str


class MeOut(BaseModel):
    worker: WorkerOut
    organisation: str
    plan: str
    worker_tools: bool


class SignedInOut(MeOut):
    token: str


class FarmerIn(BaseModel):
    name: str = Field(min_length=1, max_length=200)
    phone: str | None = Field(default=None, max_length=20)
    village: str | None = Field(default=None, max_length=120)
    district: str | None = Field(default=None, max_length=100)
    notes: str | None = Field(default=None, max_length=2000)


class FarmerOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    phone: str | None
    village: str | None
    district: str | None
    notes: str | None
    created_at: datetime
    updated_at: datetime


class FindingIn(BaseModel):
    class_id: str = Field(max_length=64)
    certainty: str = Field(pattern=r"^(weak|likely|very_likely)$")
    leaf_count: int = Field(ge=1, le=6)


class ScanIn(BaseModel):
    client_id: str = Field(min_length=8, max_length=64)
    crop: Crop
    verdict: str = Field(pattern=VERDICTS)
    findings: list[FindingIn] = Field(default_factory=list, max_length=6)
    model_version: str = Field(max_length=32)
    scanned_at: datetime


class ScanOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    client_id: str
    farmer_id: int
    crop: str
    verdict: str
    primary_class: str | None
    findings: list
    model_version: str
    scanned_at: datetime
