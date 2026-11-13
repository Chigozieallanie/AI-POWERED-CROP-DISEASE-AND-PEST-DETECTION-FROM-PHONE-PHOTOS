import pytest

from app.distribution.application.publish import (
    LatestPacks,
    PublishContent,
    PublishModel,
)
from app.distribution.domain.packs import (
    PackInfo,
    next_content_version,
    pick_latest,
    version_key,
)

from ..fakes import FakeUnitOfWorkBase


def pack(kind, name, version, min_app="0.0.0", id=1):
    return PackInfo(id=id, kind=kind, name=name, version=version, file=f"{name}-{version}", sha256="s",
                    size_bytes=1, min_app_version=min_app)


def test_version_key_orders_numerically():
    assert version_key("1.10.0") > version_key("1.9.3")


def test_version_key_rejects_letters():
    with pytest.raises(ValueError, match="Version must be dotted numbers: 1.x"):
        version_key("1.x")


def test_pick_latest_per_kind_and_name_within_app_version():
    packs = [
        pack("model", "maize", "0.2.0"), pack("model", "maize", "0.3.0"),
        pack("model", "maize", "0.4.0", min_app="2.0.0"), pack("content", "content", "9"),
        pack("content", "content", "10"),
    ]
    latest = pick_latest(packs, "1.0.0")
    assert [(p.kind, p.name, p.version) for p in latest] == [("content", "content", "10"), ("model", "maize", "0.3.0")]


def test_next_content_version():
    assert next_content_version(["1", "9", "10"]) == "11"
    assert next_content_version([]) == "1"


class FakePacks:
    def __init__(self) -> None:
        self.rows: list[PackInfo] = []

    def all(self) -> list[PackInfo]:
        return list(self.rows)

    def content_versions(self) -> list[str]:
        return [p.version for p in self.rows if p.kind == "content"]

    def add(self, **values) -> PackInfo:
        info = PackInfo(id=len(self.rows) + 1, **values)
        self.rows.append(info)
        return info


class FakeModelVersions:
    def __init__(self) -> None:
        self.rows: list[dict] = []

    def retire_live(self, name: str) -> None:
        for row in self.rows:
            if row["name"] == name and row["status"] == "live":
                row["status"] = "retired"

    def add_live(self, **values) -> None:
        self.rows.append({"status": "live", **values})


class FakeDistributionUnitOfWork(FakeUnitOfWorkBase):
    def __init__(self) -> None:
        super().__init__()
        self.packs = FakePacks()
        self.model_versions = FakeModelVersions()


class FakeModelFiles:
    def __init__(self, card: dict, model_sha: str) -> None:
        self.card = card
        self.model_sha = model_sha
        self.zipped: list[str] = []
        self.installed: list[str] = []

    def read(self, source):
        return self.card, self.model_sha

    def build_zip(self, source, key: str) -> tuple[str, int]:
        self.zipped.append(key)
        return "zipsha", 123

    def install(self, source, name: str) -> None:
        self.installed.append(name)


CARD = {
    "name": "maize", "version": "0.3.0", "sha256": "modelsha", "metrics": {"acc": 0.97},
    "input_size": 224, "classes": ["healthy"], "temperature": 1.0, "thresholds": {"healthy": 0.8},
}


def test_publish_model_installs_packs_and_retires_previous():
    uow = FakeDistributionUnitOfWork()
    files = FakeModelFiles(CARD, "modelsha")
    first = PublishModel(uow, files)("/src")
    second = PublishModel(uow, files)("/src", min_app_version="1.2.0")
    assert (first.kind, first.name, first.version, first.file) == ("model", "maize", "0.3.0", "packs/model/maize-0.3.0.zip")
    assert (first.sha256, first.size_bytes) == ("zipsha", 123)
    assert second.min_app_version == "1.2.0"
    assert [r["status"] for r in uow.model_versions.rows] == ["retired", "live"]
    assert uow.model_versions.rows[1]["metrics"] == {"acc": 0.97} and uow.model_versions.rows[1]["sha256"] == "modelsha"
    assert files.installed == ["maize", "maize"] and uow.commits == 2


def test_publish_model_rejects_mismatched_sha():
    uow = FakeDistributionUnitOfWork()
    files = FakeModelFiles(CARD, "othersha")
    with pytest.raises(ValueError, match="does not match the SHA-256 in its model card"):
        PublishModel(uow, files)("/src")
    assert files.zipped == [] and files.installed == [] and uow.packs.rows == []


def test_publish_model_rejects_bad_version():
    with pytest.raises(ValueError):
        PublishModel(FakeDistributionUnitOfWork(), FakeModelFiles({**CARD, "version": "v3"}, "modelsha"))("/src")


class FakeContentFiles:
    def __init__(self) -> None:
        self.built: list[tuple[str, str]] = []

    def build(self, key: str, version: str) -> tuple[str, int]:
        self.built.append((key, version))
        return "contentsha", 456


def test_publish_content_numbers_versions():
    uow, files = FakeDistributionUnitOfWork(), FakeContentFiles()
    first = PublishContent(uow, files)()
    second = PublishContent(uow, files)()
    assert (first.version, second.version) == ("1", "2")
    assert files.built[1] == ("packs/content/content-2.sqlite", "2")
    assert (second.kind, second.name, second.sha256, second.size_bytes) == ("content", "content", "contentsha", 456)


def test_latest_packs():
    uow = FakeDistributionUnitOfWork()
    uow.packs.rows = [pack("model", "gate", "0.1.0"), pack("model", "gate", "0.2.0", id=2)]
    assert [p.id for p in LatestPacks(uow)("1.0.0")] == [2]


@pytest.mark.parametrize("missing", ["input_size", "classes", "temperature", "thresholds"])
def test_publish_model_rejects_incomplete_card(missing):
    full = {**CARD, "input_size": 224, "classes": ["healthy"], "temperature": 1.0, "thresholds": {"healthy": 0.8}}
    card = {k: v for k, v in full.items() if k != missing}
    uow, files = FakeDistributionUnitOfWork(), FakeModelFiles(card, "modelsha")
    with pytest.raises(ValueError, match=f"model card is missing {missing}"):
        PublishModel(uow, files)("/src")
    assert files.zipped == [] and files.installed == [] and uow.packs.rows == []
