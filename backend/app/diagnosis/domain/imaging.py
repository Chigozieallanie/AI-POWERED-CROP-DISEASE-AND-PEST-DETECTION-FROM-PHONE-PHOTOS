"""Photo checks and preparation. The phone app does the same steps in Dart."""

import io
from dataclasses import dataclass

import numpy as np
from PIL import Image, ImageOps, UnidentifiedImageError

from app.shared.domain.errors import Invalid

ALLOWED_FORMATS = ("JPEG", "PNG", "WEBP")


@dataclass(frozen=True)
class ImageLimits:
    max_bytes: int
    max_pixels: int
    min_brightness: float
    min_sharpness: float


def decode_image(data: bytes, index: int, limits: ImageLimits) -> Image.Image:
    if len(data) > limits.max_bytes:
        raise Invalid("invalid_image", f"Image {index} is too large.")
    try:
        image = Image.open(io.BytesIO(data), formats=ALLOWED_FORMATS)
        if image.width * image.height > limits.max_pixels:
            raise Invalid("invalid_image", f"Image {index} has too many pixels.")
        image = ImageOps.exif_transpose(image)
        return image.convert("RGB")
    except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError) as exc:
        raise Invalid("invalid_image", f"Image {index} cannot be read.") from exc


def quality_status(image: Image.Image, limits: ImageLimits) -> str | None:
    gray = np.asarray(ImageOps.contain(image.convert("L"), (512, 512)), dtype=np.float32)
    if gray.mean() < limits.min_brightness:
        return "too_dark"
    laplacian = (
        gray[:-2, 1:-1] + gray[2:, 1:-1] + gray[1:-1, :-2] + gray[1:-1, 2:] - 4 * gray[1:-1, 1:-1]
    )
    if laplacian.size == 0 or float(laplacian.var()) < limits.min_sharpness:
        return "too_blurry"
    return None


def center_square(image: Image.Image, keep: float) -> Image.Image:
    """Crop the centre square that keeps `keep` of the shorter side."""
    side = max(1, round(min(image.size) * keep))
    left = (image.width - side) // 2
    top = (image.height - side) // 2
    return image.crop((left, top, left + side, top + side))


def to_batch(image: Image.Image, size: int, keep: float = 1.0) -> np.ndarray:
    resized = center_square(image, keep).resize((size, size), Image.Resampling.BILINEAR)
    return np.expand_dims(np.asarray(resized, dtype=np.float32), 0)


def strip_metadata_jpeg(image: Image.Image) -> bytes:
    """Saving only the pixels drops EXIF, which is where phones put GPS."""
    clean = io.BytesIO()
    image.save(clean, "JPEG", quality=90)
    return clean.getvalue()
