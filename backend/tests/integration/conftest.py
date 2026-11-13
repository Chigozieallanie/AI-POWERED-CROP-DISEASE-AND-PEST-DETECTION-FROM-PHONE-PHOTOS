"""Database fixtures for tests that run the real app against PostgreSQL."""

from pathlib import Path

import numpy as np
import pytest
from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy import text

from app.cli import create_key, seed
from app.diagnosis.domain.model import ModelCard
from app.diagnosis.infrastructure.models import ModelRegistry
from app.main import create_app
from app.shared.infrastructure.config import get_settings
from app.shared.infrastructure.db import SessionLocal, engine

ROOT = Path(__file__).resolve().parents[2]


class FakeModel:
    def __init__(self, card: ModelCard, output: list[float]) -> None:
        self.card = card
        self.output = output

    def predict(self, batch: np.ndarray) -> np.ndarray:
        assert batch.shape == (1, self.card.input_size, self.card.input_size, 3)
        return np.array([self.output], dtype=np.float32)


def _card(name: str, classes: list[str], experimental: list[str] | None = None) -> ModelCard:
    return ModelCard(
        name=name,
        version="1.0.0",
        input_size=224,
        classes=classes,
        temperature=1.0,
        thresholds={label: 0.7 for label in classes},
        experimental_classes=experimental or [],
    )


@pytest.fixture(scope="session", autouse=True)
def migrated():
    config = Config(str(ROOT / "alembic.ini"))
    config.set_main_option("script_location", str(ROOT / "migrations"))
    command.upgrade(config, "head")


@pytest.fixture(autouse=True)
def clean_database(migrated):
    with engine.begin() as connection:
        connection.execute(
            text(
                "TRUNCATE plans, tenants, api_keys, usage_counters, usage_events, classes, advice,"
                " places, model_versions, packs, diagnosis_log, contributions, reports, workers, otp_codes,"
                " worker_sessions, farmers, farmer_scans, upgrade_requests"
                " RESTART IDENTITY CASCADE"
            )
        )
    with SessionLocal() as db:
        seed(db, get_settings().content_dir)


@pytest.fixture
def db():
    with SessionLocal() as session:
        yield session


@pytest.fixture
def models() -> ModelRegistry:
    return ModelRegistry(
        {
            "gate": FakeModel(_card("gate", ["cassava_leaf", "maize_leaf", "other"]), [0.98, 0.01, 0.01]),
            "cassava": FakeModel(
                _card("cassava", ["healthy", "cassava_mosaic", "cassava_brown_streak"]),
                [0.02, 0.95, 0.03],
            ),
            "maize": FakeModel(
                _card(
                    "maize",
                    ["healthy", "maize_leaf_blight", "maize_streak_virus", "fall_armyworm"],
                    ["fall_armyworm"],
                ),
                [0.01, 0.01, 0.01, 0.97],
            ),
        }
    )


@pytest.fixture
def client(models):
    with TestClient(create_app(models)) as test_client:
        yield test_client


@pytest.fixture
def api_key(db) -> str:
    return create_key(db, "acme", "Acme Agri", "starter")


@pytest.fixture
def auth(api_key) -> dict[str, str]:
    return {"X-API-Key": api_key}
