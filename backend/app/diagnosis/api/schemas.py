from pydantic import BaseModel


class LeafOut(BaseModel):
    index: int
    status: str
    label: str | None
    score: float | None


class FindingOut(BaseModel):
    class_id: str
    certainty: str
    leaf_count: int
    experimental: bool
    referral_type: str | None


class VerdictOut(BaseModel):
    state: str
    accepted_leaves: int
    findings: list[FindingOut]
    referral_type: str | None


class DiagnosisOut(BaseModel):
    crop: str
    leaves: list[LeafOut]
    verdict: VerdictOut
    model_versions: dict[str, str]
