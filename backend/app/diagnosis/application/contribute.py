import uuid

from app.diagnosis.application.ports import DiagnosisUnitOfWork, FileStore
from app.diagnosis.domain.imaging import ImageLimits, decode_image, strip_metadata_jpeg
from app.shared.domain.crop import Crop


class Contribute:
    """Keeps a farmer's photo, with consent, for future training. Location data is removed."""

    def __init__(self, uow: DiagnosisUnitOfWork, store: FileStore, limits: ImageLimits) -> None:
        self.uow = uow
        self.store = store
        self.limits = limits

    def __call__(self, consent_version: str, crop: Crop, image: bytes, predicted_class: str | None) -> int:
        clean = strip_metadata_jpeg(decode_image(image, 0, self.limits))
        key = f"contributions/{uuid.uuid4().hex}.jpg"
        self.store.put_bytes(key, clean)
        with self.uow:
            new_id = self.uow.contributions.add(consent_version, crop, predicted_class, key)
            self.uow.commit()
        return new_id
