from fastapi import Depends, Request
from sqlalchemy.orm import Session

from app.diagnosis.application.contribute import Contribute
from app.diagnosis.application.diagnose_plant import DiagnosePlant, LogDiagnosis
from app.diagnosis.domain.imaging import ImageLimits
from app.diagnosis.infrastructure.repositories import DiagnosisUnitOfWork
from app.shared.infrastructure.config import Settings, get_settings
from app.shared.infrastructure.db import get_db
from app.shared.infrastructure.storage import LocalStorage


def image_limits(settings: Settings = Depends(get_settings)) -> ImageLimits:
    return ImageLimits(
        max_bytes=settings.max_image_bytes,
        max_pixels=settings.max_image_pixels,
        min_brightness=settings.min_brightness,
        min_sharpness=settings.min_sharpness,
    )


def get_diagnose_plant(
    request: Request,
    limits: ImageLimits = Depends(image_limits),
    settings: Settings = Depends(get_settings),
) -> DiagnosePlant:
    return DiagnosePlant(request.app.state.models, limits, settings.gate_min_score)


def get_log_diagnosis(db: Session = Depends(get_db)) -> LogDiagnosis:
    return LogDiagnosis(DiagnosisUnitOfWork(db))


def get_contribute(
    db: Session = Depends(get_db),
    limits: ImageLimits = Depends(image_limits),
    settings: Settings = Depends(get_settings),
) -> Contribute:
    return Contribute(DiagnosisUnitOfWork(db), LocalStorage(settings.storage_dir), limits)
