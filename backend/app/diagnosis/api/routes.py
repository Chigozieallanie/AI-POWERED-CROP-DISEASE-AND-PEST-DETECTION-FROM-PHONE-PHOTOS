from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, UploadFile
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.advisory.infrastructure.orm import ProblemClass
from app.diagnosis.api.deps import get_contribute, get_diagnose_plant, get_log_diagnosis
from app.diagnosis.api.schemas import DiagnosisOut, FindingOut, LeafOut, VerdictOut
from app.diagnosis.application.contribute import Contribute
from app.diagnosis.application.diagnose_plant import DiagnosePlant, LogDiagnosis
from app.diagnosis.domain.model import class_id_for, overall_referral
from app.errors import ApiError
from app.security import metered_tenant
from app.shared.api.rate_limit import rate_limited
from app.shared.api.schemas import CreatedOut
from app.shared.domain.crop import Crop
from app.shared.infrastructure.config import Settings, get_settings
from app.shared.infrastructure.db import get_db

MAX_LEAVES = 6

partner_router = APIRouter(prefix="/v1", tags=["Partner API"])
app_router = APIRouter(prefix="/app/v1", tags=["Mobile app"], dependencies=[Depends(rate_limited)])


@partner_router.post("/diagnose", response_model=DiagnosisOut)
def diagnose(
    crop: Annotated[Crop, Form()],
    images: Annotated[list[UploadFile], File(description="1 to 6 leaves from one plant")],
    tenant=Depends(metered_tenant),
    diagnose_plant: DiagnosePlant = Depends(get_diagnose_plant),
    log_diagnosis: LogDiagnosis = Depends(get_log_diagnosis),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> DiagnosisOut:
    if len(images) > MAX_LEAVES:
        raise ApiError(422, "invalid_request", f"Send at most {MAX_LEAVES} images.")
    result = diagnose_plant(crop, [upload.file.read(settings.max_image_bytes + 1) for upload in images])

    referrals = {c.id: (c.referral_type.value if c.referral_type else None) for c in db.scalars(select(ProblemClass))}
    findings = [
        FindingOut(
            class_id=class_id_for(crop.value, finding.label),
            certainty=finding.certainty,
            leaf_count=finding.leaf_count,
            experimental=finding.experimental,
            referral_type=referrals.get(class_id_for(crop.value, finding.label)),
        )
        for finding in result.verdict.findings
    ]
    log_diagnosis(tenant.id, crop, result)

    return DiagnosisOut(
        crop=crop.value,
        leaves=[LeafOut(index=leaf.index, status=leaf.status, label=leaf.label, score=leaf.score) for leaf in result.leaves],
        verdict=VerdictOut(
            state=result.verdict.state,
            accepted_leaves=result.verdict.accepted_leaves,
            findings=findings,
            referral_type=overall_referral([f.referral_type for f in findings], result.verdict.state),
        ),
        model_versions={"gate": result.gate_version, "crop": result.crop_version},
    )


@app_router.post("/contributions", response_model=CreatedOut, status_code=201)
def create_contribution(
    consent_version: Annotated[str, Form(min_length=1, max_length=32)],
    crop: Annotated[Crop, Form()],
    image: Annotated[UploadFile, File()],
    predicted_class: Annotated[str | None, Form(max_length=64)] = None,
    contribute: Contribute = Depends(get_contribute),
    settings: Settings = Depends(get_settings),
) -> CreatedOut:
    new_id = contribute(consent_version, crop, image.file.read(settings.max_image_bytes + 1), predicted_class)
    return CreatedOut(id=new_id)
