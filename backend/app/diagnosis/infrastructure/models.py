import json
import threading
from pathlib import Path

import numpy as np

from app.diagnosis.domain.model import Model, ModelCard


def read_card(path: Path) -> ModelCard:
    return ModelCard.from_dict(json.loads(path.read_text()))


class LiteRtModel:
    def __init__(self, directory: Path) -> None:
        from ai_edge_litert.interpreter import Interpreter

        self.card = read_card(directory / "model_card.json")
        self._interpreter = Interpreter(model_path=str(directory / "model.tflite"))
        self._interpreter.allocate_tensors()
        self._input = self._interpreter.get_input_details()[0]["index"]
        self._output = self._interpreter.get_output_details()[0]["index"]
        self._lock = threading.Lock()  # An interpreter must not run concurrently.

    def predict(self, batch: np.ndarray) -> np.ndarray:
        with self._lock:
            self._interpreter.set_tensor(self._input, batch)
            self._interpreter.invoke()
            return self._interpreter.get_tensor(self._output).copy()


class ModelRegistry:
    """The models loaded on this server, by name: gate, cassava, maize."""

    def __init__(self, models: dict[str, Model]) -> None:
        self.models = models

    @classmethod
    def from_directory(cls, root: Path) -> "ModelRegistry":
        models: dict[str, Model] = {}
        if root.is_dir():
            for directory in sorted(root.iterdir()):
                if (directory / "model.tflite").is_file():
                    models[directory.name] = LiteRtModel(directory)
        return cls(models)

    def get(self, name: str) -> Model | None:
        return self.models.get(name)
