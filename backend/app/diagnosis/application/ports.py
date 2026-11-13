from typing import Protocol

from app.diagnosis.domain.model import Model
from app.shared.domain.crop import Crop
from app.shared.domain.unit_of_work import UnitOfWork


class ModelCatalog(Protocol):
    def get(self, name: str) -> Model | None: ...


class FileStore(Protocol):
    def put_bytes(self, key: str, data: bytes) -> None: ...


class DiagnosisLogRepository(Protocol):
    def add(self, tenant_id: int, crop: Crop, verdict: str, model_version: str) -> None: ...


class ContributionRepository(Protocol):
    def add(self, consent_version: str, crop: Crop, predicted_class: str | None, file: str) -> int:
        """Store the record and return its new id."""
        ...


class DiagnosisUnitOfWork(UnitOfWork, Protocol):
    logs: DiagnosisLogRepository
    contributions: ContributionRepository
