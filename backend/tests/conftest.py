import os
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
_files = tempfile.mkdtemp(prefix="crop-tests-")

os.environ.update(
    DATABASE_URL=os.environ.get(
        "TEST_DATABASE_URL", "postgresql+psycopg://crop_tester:test-only@127.0.0.1:5544/crop_test"
    ),
    ADMIN_USERNAME="staff",
    ADMIN_PASSWORD="test-password",
    SESSION_SECRET="test-secret",
    STORAGE_DIR=f"{_files}/storage",
    MODEL_DIR=f"{_files}/models",
    CONTENT_DIR=str(ROOT.parent / "content"),
    APP_RATE_LIMIT_PER_MINUTE="100000",
    # Synthetic test images use a low threshold.
    MIN_SHARPNESS="30",
)
