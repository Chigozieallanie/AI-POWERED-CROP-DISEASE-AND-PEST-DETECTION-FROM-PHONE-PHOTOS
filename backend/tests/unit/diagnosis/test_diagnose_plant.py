import io

import numpy as np
import pytest
from PIL import Image

from app.diagnosis.application.diagnose_plant import DiagnosePlant
from app.diagnosis.domain.imaging import ImageLimits
from app.shared.domain.crop import Crop
from app.shared.domain.errors import Unavailable

from .fakes import FakeCatalog, FakeModel, card

LIMITS = ImageLimits(max_bytes=1_000_000, max_pixels=4_000_000, min_brightness=40, min_sharpness=30)
GATE_CLASSES = ["cassava_leaf", "maize_leaf", "other"]
CASSAVA_CLASSES = ["healthy", "cassava_mosaic", "cassava_brown_streak"]


def leaf(seed: int = 1) -> bytes:
    pixels = np.random.default_rng(seed).integers(40, 220, (300, 300, 3), dtype=np.uint8)
    out = io.BytesIO()
    Image.fromarray(pixels).save(out, "JPEG")
    return out.getvalue()


def diagnose(gate_output: list[float], crop_output: list[float] = (0.02, 0.95, 0.03)) -> DiagnosePlant:
    catalog = FakeCatalog(
        {
            "gate": FakeModel(card("gate", GATE_CLASSES), gate_output),
            "cassava": FakeModel(card("cassava", CASSAVA_CLASSES), list(crop_output)),
        }
    )
    return DiagnosePlant(catalog, LIMITS, gate_min_score=0.6)


def test_missing_model_is_unavailable():
    with pytest.raises(Unavailable) as error:
        diagnose([0.98, 0.01, 0.01])(Crop.maize, [leaf()])
    assert error.value.code == "model_unavailable"
    assert error.value.message == "The maize model is not installed on this server."


def test_other_is_not_leaf():
    result = diagnose([0.01, 0.01, 0.98])(Crop.cassava, [leaf()])
    assert [leaf.status for leaf in result.leaves] == ["not_leaf"]


def test_low_gate_score_is_not_leaf():
    result = diagnose([0.5, 0.3, 0.2])(Crop.cassava, [leaf()])
    assert [leaf.status for leaf in result.leaves] == ["not_leaf"]


def test_wrong_crop_leaf():
    result = diagnose([0.01, 0.98, 0.01])(Crop.cassava, [leaf()])
    assert [leaf.status for leaf in result.leaves] == ["wrong_crop"]


def test_accepted_leaves_feed_verdict():
    result = diagnose([0.98, 0.01, 0.01])(Crop.cassava, [leaf(1), leaf(2), leaf(3)])
    assert [leaf.status for leaf in result.leaves] == ["accepted"] * 3
    assert result.leaves[0].label == "cassava_mosaic"
    assert result.verdict.state == "problem_found"
    assert [(f.label, f.certainty, f.leaf_count) for f in result.verdict.findings] == [
        ("cassava_mosaic", "very_likely", 3)
    ]


def test_versions_reported():
    result = diagnose([0.98, 0.01, 0.01])(Crop.cassava, [leaf()])
    assert (result.gate_version, result.crop_version) == ("1.0.0", "1.0.0")


def test_log_diagnosis_stores_verdict_and_commits():
    from app.diagnosis.application.diagnose_plant import LogDiagnosis

    from .fakes import FakeUnitOfWork

    result = diagnose([0.98, 0.01, 0.01])(Crop.cassava, [leaf(1), leaf(2), leaf(3)])
    uow = FakeUnitOfWork()
    LogDiagnosis(uow)(7, Crop.cassava, result)
    assert uow.logs.rows == [(7, Crop.cassava, "problem_found", "1.0.0")]
    assert uow.commits == 1
