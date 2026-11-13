from typing import Self

from sqlalchemy.orm import Session


class SqlUnitOfWork:
    """Wraps one SQLAlchemy session for one change.

    The session belongs to the caller (one per request, or one per CLI command), so the
    unit of work never closes it. Leaving the block without commit() rolls back.
    Areas subclass it and attach their repositories in _attach.
    """

    def __init__(self, session: Session) -> None:
        self.session = session
        self._attach(session)

    def __enter__(self) -> Self:
        return self

    def __exit__(self, *args: object) -> None:
        self.session.rollback()

    def _attach(self, session: Session) -> None:
        pass

    def commit(self) -> None:
        self.session.commit()

    def rollback(self) -> None:
        self.session.rollback()
