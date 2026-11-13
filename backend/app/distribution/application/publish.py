from typing import Any, Protocol

from app.distribution.domain.packs import (
    CONTENT,
    CONTENT_PACK_NAME,
    MODEL,
    PackInfo,
    check_model,
    content_pack_key,
    model_pack_key,
    next_content_version,
    pick_latest,
)
from app.shared.domain.unit_of_work import UnitOfWork


class PackRepository(Protocol):
    def all(self) -> list[PackInfo]: ...

    def content_versions(self) -> list[str]: ...

    def add(self, **values: Any) -> PackInfo: ...


class ModelVersionRepository(Protocol):
    def retire_live(self, name: str) -> None: ...

    def add_live(self, *, name: str, version: str, file: str, sha256: str, metrics: dict) -> None: ...


class DistributionUnitOfWork(UnitOfWork, Protocol):
    packs: PackRepository
    model_versions: ModelVersionRepository


class ModelFiles(Protocol):
    def read(self, source: Any) -> tuple[dict, str]:
        """Return the model card and the model file's SHA-256."""
        ...

    def build_zip(self, source: Any, key: str) -> tuple[str, int]:
        """Write the phone pack. Returns its SHA-256 and size."""
        ...

    def install(self, source: Any, name: str) -> None:
        """Copy the model where the API loads it."""
        ...


class ContentFiles(Protocol):
    def build(self, key: str, version: str) -> tuple[str, int]:
        """Write the content database. Returns its SHA-256 and size."""
        ...


class PublishModel:
    """Installs a trained model for the API and publishes it as a pack for phones."""

    def __init__(self, uow: DistributionUnitOfWork, files: ModelFiles) -> None:
        self.uow = uow
        self.files = files

    def __call__(self, source: Any, min_app_version: str = "0.0.0") -> PackInfo:
        card, model_sha = self.files.read(source)
        check_model(card, model_sha, f"{source}/model.tflite")
        key = model_pack_key(card["name"], card["version"])
        pack_sha, size = self.files.build_zip(source, key)
        self.files.install(source, card["name"])
        with self.uow:
            self.uow.model_versions.retire_live(card["name"])
            self.uow.model_versions.add_live(
                name=card["name"], version=card["version"], file=key, sha256=model_sha,
                metrics=card.get("metrics", {}),
            )
            pack = self.uow.packs.add(
                kind=MODEL, name=card["name"], version=card["version"], file=key, sha256=pack_sha,
                size_bytes=size, min_app_version=min_app_version,
            )
            self.uow.commit()
        return pack


class PublishContent:
    """Builds a new offline content pack (classes, advice, places) for phones."""

    def __init__(self, uow: DistributionUnitOfWork, files: ContentFiles) -> None:
        self.uow = uow
        self.files = files

    def __call__(self) -> PackInfo:
        with self.uow:
            version = next_content_version(self.uow.packs.content_versions())
            key = content_pack_key(version)
            sha, size = self.files.build(key, version)
            pack = self.uow.packs.add(
                kind=CONTENT, name=CONTENT_PACK_NAME, version=version, file=key, sha256=sha,
                size_bytes=size, min_app_version="0.0.0",
            )
            self.uow.commit()
        return pack


class LatestPacks:
    def __init__(self, uow: DistributionUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, app_version: str) -> list[PackInfo]:
        with self.uow:
            return pick_latest(self.uow.packs.all(), app_version)
