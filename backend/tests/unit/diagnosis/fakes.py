import numpy as np

from app.diagnosis.domain.model import Model, ModelCard


def card(name: str, classes: list[str], experimental: list[str] | None = None, threshold: float = 0.7) -> ModelCard:
    return ModelCard(
        name=name,
        version="1.0.0",
        input_size=32,
        classes=classes,
        temperature=1.0,
        thresholds={label: threshold for label in classes},
        experimental_classes=experimental or [],
    )


class FakeModel:
    def __init__(self, card: ModelCard, output: list[float]) -> None:
        self.card = card
        self.output = output

    def predict(self, batch: np.ndarray) -> np.ndarray:
        assert batch.shape == (1, self.card.input_size, self.card.input_size, 3)
        return np.array([self.output], dtype=np.float32)


class FakeCatalog:
    def __init__(self, models: dict[str, Model]) -> None:
        self.models = models

    def get(self, name: str) -> Model | None:
        return self.models.get(name)


class FakeRows:
    def __init__(self) -> None:
        self.rows: list[tuple] = []

    def add(self, *values) -> int:
        self.rows.append(values)
        return len(self.rows)


class FakeUnitOfWork:
    def __init__(self) -> None:
        self.commits = 0
        self.logs = FakeRows()
        self.contributions = FakeRows()

    def __enter__(self):
        return self

    def __exit__(self, *args: object) -> None:
        pass

    def commit(self) -> None:
        self.commits += 1

    def rollback(self) -> None:
        pass
