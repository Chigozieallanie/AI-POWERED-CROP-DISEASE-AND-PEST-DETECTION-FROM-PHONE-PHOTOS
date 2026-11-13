import io

import numpy as np
import pytest
from PIL import Image

from app.diagnosis.domain.imaging import (
    ImageLimits,
    center_square,
    decode_image,
    quality_status,
    strip_metadata_jpeg,
)
from app.shared.domain.errors import Invalid

LIMITS = ImageLimits(max_bytes=1_000_000, max_pixels=4_000_000, min_brightness=40, min_sharpness=30)


def jpeg(image: Image.Image, **kwargs) -> bytes:
    out = io.BytesIO()
    image.save(out, "JPEG", **kwargs)
    return out.getvalue()


def textured(seed: int = 1) -> Image.Image:
    pixels = np.random.default_rng(seed).integers(40, 220, (300, 300, 3), dtype=np.uint8)
    return Image.fromarray(pixels)


def test_center_square_keeps_share_of_short_side():
    image = Image.new("RGB", (400, 300))
    image.putpixel((200, 150), (255, 0, 0))
    cropped = center_square(image, 0.6)
    assert cropped.size == (180, 180)
    assert cropped.getpixel((90, 90)) == (255, 0, 0)
    assert center_square(image, 1.0).size == (300, 300)


def test_dark_photo_is_too_dark():
    assert quality_status(Image.new("RGB", (100, 100), (10, 10, 10)), LIMITS) == "too_dark"


def test_flat_photo_is_too_blurry():
    assert quality_status(Image.new("RGB", (100, 100), (120, 160, 90)), LIMITS) == "too_blurry"


def test_textured_photo_passes():
    assert quality_status(textured(), LIMITS) is None


def test_oversized_bytes_rejected():
    with pytest.raises(Invalid) as error:
        decode_image(b"x" * 1_000_001, 0, LIMITS)
    assert error.value.code == "invalid_image"
    assert error.value.message == "Image 0 is too large."


def test_unreadable_bytes_rejected():
    with pytest.raises(Invalid) as error:
        decode_image(b"not an image", 2, LIMITS)
    assert error.value.message == "Image 2 cannot be read."


def test_too_many_pixels_rejected():
    small = ImageLimits(max_bytes=1_000_000, max_pixels=100, min_brightness=40, min_sharpness=30)
    with pytest.raises(Invalid) as error:
        decode_image(jpeg(textured()), 1, small)
    assert error.value.message == "Image 1 has too many pixels."


def test_strip_metadata_drops_exif():
    exif = Image.Exif()
    exif[0x010F] = "PhoneMaker"
    exif.get_ifd(0x8825)[1] = "N"
    image = decode_image(jpeg(textured(), exif=exif), 0, LIMITS)
    assert not Image.open(io.BytesIO(strip_metadata_jpeg(image))).getexif()
