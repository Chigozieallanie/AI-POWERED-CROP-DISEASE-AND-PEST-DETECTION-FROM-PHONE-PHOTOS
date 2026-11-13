import io
import re

import numpy as np
import pytest
from PIL import Image

from app.diagnosis.application.contribute import Contribute
from app.diagnosis.domain.imaging import ImageLimits
from app.diagnosis.domain.model import overall_referral
from app.shared.domain.crop import Crop
from app.shared.domain.errors import Invalid

from .fakes import FakeUnitOfWork

LIMITS = ImageLimits(max_bytes=1_000_000, max_pixels=4_000_000, min_brightness=40, min_sharpness=30)


class FakeStore:
    def __init__(self) -> None:
        self.files: dict[str, bytes] = {}

    def put_bytes(self, key: str, data: bytes) -> None:
        self.files[key] = data


def photo() -> bytes:
    out = io.BytesIO()
    pixels = np.random.default_rng(1).integers(40, 220, (100, 100, 3), dtype=np.uint8)
    Image.fromarray(pixels).save(out, "JPEG")
    return out.getvalue()


def test_saves_clean_jpeg_and_row():
    store, uow = FakeStore(), FakeUnitOfWork()
    new_id = Contribute(uow, store, LIMITS)("v1", Crop.maize, photo(), "maize_rust")
    [(key, data)] = store.files.items()
    assert re.fullmatch(r"contributions/[0-9a-f]{32}\.jpg", key)
    assert Image.open(io.BytesIO(data)).format == "JPEG"
    assert uow.contributions.rows == [("v1", Crop.maize, "maize_rust", key)]
    assert (new_id, uow.commits) == (1, 1)


def test_bad_image_saves_nothing():
    store, uow = FakeStore(), FakeUnitOfWork()
    with pytest.raises(Invalid):
        Contribute(uow, store, LIMITS)("v1", Crop.maize, b"junk", None)
    assert store.files == {} and uow.contributions.rows == [] and uow.commits == 0


def test_overall_referral_uses_first_finding():
    assert overall_referral(["dealer", "clean_cuttings"], "problem_found") == "dealer"


def test_overall_referral_none_when_healthy():
    assert overall_referral([], "healthy") is None


def test_overall_referral_extension_office_when_unsure():
    assert overall_referral([], "not_sure") == "extension_office"
