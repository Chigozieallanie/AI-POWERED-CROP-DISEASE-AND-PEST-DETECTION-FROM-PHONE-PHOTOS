from app.diagnosis.application.ports import DiagnosisUnitOfWork, ModelCatalog
from app.diagnosis.domain.imaging import (
    ImageLimits,
    decode_image,
    quality_status,
    to_batch,
)
from app.diagnosis.domain.model import (
    GATE_MODEL,
    Diagnosis,
    LeafResult,
    Model,
    calibrate,
)
from app.diagnosis.domain.verdict import LeafScore, plant_verdict
from app.shared.domain.crop import Crop
from app.shared.domain.errors import Unavailable


def _top(model: Model, image) -> tuple[str, float]:
    raw = model.predict(to_batch(image, model.card.input_size, model.card.center_crop))[0]
    calibrated = calibrate(raw, model.card.temperature)
    best = int(calibrated.argmax())
    return model.card.classes[best], float(calibrated[best])


class DiagnosePlant:
    """Checks each leaf photo, runs the leaf check then the crop model, and decides."""

    def __init__(self, catalog: ModelCatalog, limits: ImageLimits, gate_min_score: float) -> None:
        self.catalog = catalog
        self.limits = limits
        self.gate_min_score = gate_min_score

    def __call__(self, crop: Crop, images: list[bytes]) -> Diagnosis:
        gate, crop_model = self.catalog.get(GATE_MODEL), self.catalog.get(crop.value)
        if gate is None or crop_model is None:
            raise Unavailable("model_unavailable", f"The {crop.value} model is not installed on this server.")
        decoded = [decode_image(data, index, self.limits) for index, data in enumerate(images)]

        leaves: list[LeafResult] = []
        scores: list[LeafScore] = []
        for index, image in enumerate(decoded):
            problem = quality_status(image, self.limits)
            if problem is not None:
                leaves.append(LeafResult(index, problem))
                continue
            gate_label, gate_score = _top(gate, image)
            if gate_label == "other" or gate_score < self.gate_min_score:
                leaves.append(LeafResult(index, "not_leaf"))
                continue
            if gate_label != f"{crop.value}_leaf":
                leaves.append(LeafResult(index, "wrong_crop"))
                continue
            label, score = _top(crop_model, image)
            leaves.append(LeafResult(index, "accepted", label, round(score, 4)))
            scores.append(LeafScore(label, score))

        card = crop_model.card
        verdict = plant_verdict(scores, card.thresholds, card.experimental_classes)
        return Diagnosis(leaves, verdict, gate.card.version, card.version)


class LogDiagnosis:
    """Keeps a record with no image and no location, for usage reports."""

    def __init__(self, uow: DiagnosisUnitOfWork) -> None:
        self.uow = uow

    def __call__(self, tenant_id: int, crop: Crop, diagnosis: Diagnosis) -> None:
        with self.uow:
            self.uow.logs.add(tenant_id, crop, diagnosis.verdict.state, diagnosis.crop_version)
            self.uow.commit()
