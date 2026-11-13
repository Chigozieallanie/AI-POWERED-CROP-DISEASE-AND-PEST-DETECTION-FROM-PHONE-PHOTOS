from sqlalchemy.orm import Session

from app.advisory.infrastructure.orm import Place, Report
from app.shared.infrastructure.unit_of_work import SqlUnitOfWork


class SqlPlaces:
    def __init__(self, session: Session) -> None:
        self.session = session

    def exists(self, place_id: int) -> bool:
        return self.session.get(Place, place_id) is not None


class SqlReports:
    def __init__(self, session: Session) -> None:
        self.session = session

    def add(self, place_id: int, message: str) -> int:
        report = Report(place_id=place_id, message=message)
        self.session.add(report)
        self.session.flush()
        return report.id


class AdvisoryUnitOfWork(SqlUnitOfWork):
    def _attach(self, session: Session) -> None:
        self.places = SqlPlaces(session)
        self.reports = SqlReports(session)
