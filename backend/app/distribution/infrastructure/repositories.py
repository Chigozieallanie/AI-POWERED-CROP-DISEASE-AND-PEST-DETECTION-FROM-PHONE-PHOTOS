from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.distribution.domain.packs import PackInfo
from app.distribution.infrastructure.orm import (
    ModelStatus,
    ModelVersion,
    Pack,
    PackKind,
)
from app.shared.infrastructure.unit_of_work import SqlUnitOfWork


def to_info(pack: Pack) -> PackInfo:
    return PackInfo(
        id=pack.id, kind=pack.kind.value, name=pack.name, version=pack.version, file=pack.file,
        sha256=pack.sha256, size_bytes=pack.size_bytes, min_app_version=pack.min_app_version,
    )


class SqlPacks:
    def __init__(self, session: Session) -> None:
        self.session = session

    def all(self) -> list[PackInfo]:
        return [to_info(p) for p in self.session.scalars(select(Pack))]

    def get(self, pack_id: int) -> PackInfo | None:
        pack = self.session.get(Pack, pack_id)
        return to_info(pack) if pack else None

    def content_versions(self) -> list[str]:
        return list(self.session.scalars(select(Pack.version).where(Pack.kind == PackKind.content)))

    def add(self, **values: Any) -> PackInfo:
        pack = Pack(**{**values, "kind": PackKind(values["kind"])})
        self.session.add(pack)
        self.session.flush()
        return to_info(pack)


class SqlModelVersions:
    def __init__(self, session: Session) -> None:
        self.session = session

    def retire_live(self, name: str) -> None:
        for previous in self.session.scalars(
            select(ModelVersion).where(ModelVersion.name == name, ModelVersion.status == ModelStatus.live)
        ):
            previous.status = ModelStatus.retired

    def add_live(self, *, name: str, version: str, file: str, sha256: str, metrics: dict) -> None:
        self.session.add(
            ModelVersion(name=name, version=version, file=file, sha256=sha256, metrics=metrics, status=ModelStatus.live)
        )


class DistributionUnitOfWork(SqlUnitOfWork):
    def _attach(self, session: Session) -> None:
        self.packs = SqlPacks(session)
        self.model_versions = SqlModelVersions(session)
