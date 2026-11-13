import json
import shutil
import sqlite3
import tempfile
import zipfile
from pathlib import Path
from typing import Protocol

from app.shared.infrastructure.storage import LocalStorage, sha256_file


class ContentSource(Protocol):
    """Rows for the offline content database, already in column order."""

    def classes(self) -> list[tuple]: ...

    def advice(self) -> list[tuple]: ...

    def places(self) -> list[tuple]: ...

    def is_demo(self) -> bool: ...


SCHEMA = """
CREATE TABLE metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE classes (
    id TEXT PRIMARY KEY, crop TEXT NOT NULL, kind TEXT NOT NULL, name TEXT NOT NULL,
    technical_name TEXT, referral_type TEXT
);
CREATE TABLE advice (
    class_id TEXT NOT NULL, language TEXT NOT NULL, steps_now TEXT NOT NULL,
    prevention TEXT NOT NULL, do_not TEXT NOT NULL, safety TEXT NOT NULL,
    review_status TEXT NOT NULL, reviewer TEXT, reviewed_at TEXT,
    PRIMARY KEY (class_id, language)
);
CREATE TABLE places (
    id INTEGER PRIMARY KEY, type TEXT NOT NULL, name TEXT NOT NULL, phone TEXT,
    latitude REAL NOT NULL, longitude REAL NOT NULL, district TEXT NOT NULL,
    landmark TEXT, hours TEXT, stocks TEXT, certified INTEGER NOT NULL,
    last_checked TEXT, source TEXT, is_sample INTEGER NOT NULL
);
"""


def write_content_database(path: Path, version: str, source: ContentSource) -> None:
    connection = sqlite3.connect(path)
    try:
        connection.executescript(SCHEMA)
        connection.executemany(
            "INSERT INTO metadata VALUES (?, ?)",
            [("version", version), ("demo", "1" if source.is_demo() else "0")],
        )
        connection.executemany("INSERT INTO classes VALUES (?, ?, ?, ?, ?, ?)", source.classes())
        connection.executemany("INSERT INTO advice VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)", source.advice())
        connection.executemany(
            "INSERT INTO places VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)", source.places()
        )
        connection.commit()
    finally:
        connection.close()


class LocalContentFiles:
    def __init__(self, storage: LocalStorage, source: ContentSource) -> None:
        self.storage = storage
        self.source = source

    def build(self, key: str, version: str) -> tuple[str, int]:
        target = self.storage.path(key)
        target.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory() as directory:
            built = Path(directory) / "content.sqlite"
            write_content_database(built, version, self.source)
            shutil.move(built, target)
        return sha256_file(target), target.stat().st_size


class LocalModelFiles:
    def __init__(self, storage: LocalStorage, model_dir: Path) -> None:
        self.storage = storage
        self.model_dir = model_dir

    def read(self, source: Path) -> tuple[dict, str]:
        model_file, card_file = source / "model.tflite", source / "model_card.json"
        if not model_file.is_file() or not card_file.is_file():
            raise FileNotFoundError(f"{source} needs model.tflite and model_card.json")
        return json.loads(card_file.read_text()), sha256_file(model_file)

    def build_zip(self, source: Path, key: str) -> tuple[str, int]:
        target = self.storage.path(key)
        target.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:
            archive.write(source / "model.tflite", "model.tflite")
            archive.write(source / "model_card.json", "model_card.json")
        return sha256_file(target), target.stat().st_size

    def install(self, source: Path, name: str) -> None:
        installed = self.model_dir / name
        installed.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source / "model.tflite", installed / "model.tflite")
        shutil.copy2(source / "model_card.json", installed / "model_card.json")
