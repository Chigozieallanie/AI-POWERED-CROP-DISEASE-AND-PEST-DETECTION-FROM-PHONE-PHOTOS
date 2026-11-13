"""What a model is, how its output is read, and what a diagnosis returns."""

from dataclasses import dataclass
from typing import Protocol

import numpy as np

from app.diagnosis.domain.verdict import HEALTHY, PlantVerdict

GATE_MODEL = "gate"


@dataclass(frozen=True)
class ModelCard:
    name: str
    version: str
    input_size: int
    classes: list[str]
    temperature: float
    thresholds: dict[str, float]
    experimental_classes: list[str]
    # Share of the photo's centre kept before resizing. 1.0 keeps the whole photo.
    center_crop: float = 1.0

    @classmethod
    def from_dict(cls, data: dict) -> "ModelCard":
        return cls(
            name=data["name"],
            version=data["version"],
            input_size=int(data["input_size"]),
            classes=list(data["classes"]),
            temperature=float(data["temperature"]),
            thresholds={k: float(v) for k, v in data["thresholds"].items()},
            experimental_classes=list(data.get("experimental_classes", [])),
            center_crop=float(data.get("center_crop", 1.0)),
        )


class Model(Protocol):
    card: ModelCard

    def predict(self, batch: np.ndarray) -> np.ndarray: ...


@dataclass(frozen=True)
class LeafResult:
    index: int
    status: str
    label: str | None = None
    score: float | None = None


@dataclass(frozen=True)
class Diagnosis:
    leaves: list[LeafResult]
    verdict: PlantVerdict
    gate_version: str
    crop_version: str


def calibrate(probabilities: np.ndarray, temperature: float) -> np.ndarray:
    logits = np.log(np.clip(probabilities, 1e-12, 1.0)) / temperature
    exponent = np.exp(logits - logits.max())
    return exponent / exponent.sum()


def class_id_for(crop: str, label: str) -> str:
    """Models say "healthy"; the class list has one healthy class per crop."""
    return f"{crop}_{HEALTHY}" if label == HEALTHY else label


EXTENSION_OFFICE = "extension_office"


def overall_referral(finding_referrals: list[str | None], state: str) -> str | None:
    """Where to send the farmer: the top finding's place, nowhere if healthy, else extension."""
    if finding_referrals:
        return finding_referrals[0]
    if state == "healthy":
        return None
    return EXTENSION_OFFICE
