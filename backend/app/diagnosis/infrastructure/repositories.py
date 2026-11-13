from sqlalchemy.orm import Session

from app.diagnosis.infrastructure.orm import Contribution, DiagnosisLog
from app.shared.domain.crop import Crop
from app.shared.infrastructure.unit_of_work import SqlUnitOfWork


class SqlDiagnosisLogs:
    def __init__(self, session: Session) -> None:
        self.session = session

    def add(self, tenant_id: int, crop: Crop, verdict: str, model_version: str) -> None:
        self.session.add(DiagnosisLog(tenant_id=tenant_id, crop=crop, verdict=verdict, model_version=model_version))


class SqlContributions:
    def __init__(self, session: Session) -> None:
        self.session = session

    def add(self, consent_version: str, crop: Crop, predicted_class: str | None, file: str) -> int:
        row = Contribution(consent_version=consent_version, crop=crop, predicted_class=predicted_class, file=file)
        self.session.add(row)
        self.session.flush()
        return row.id


class DiagnosisUnitOfWork(SqlUnitOfWork):
    def _attach(self, session: Session) -> None:
        self.logs = SqlDiagnosisLogs(session)
        self.contributions = SqlContributions(session)
