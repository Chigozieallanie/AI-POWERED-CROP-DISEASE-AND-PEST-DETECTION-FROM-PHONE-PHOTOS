from datetime import UTC, datetime

from app.partners.domain.keys import hash_key, new_key
from app.partners.domain.metering import minute_bucket, month_bucket, retry_after

NOW = datetime(2026, 11, 13, 9, 5, 42, tzinfo=UTC)


def test_hash_is_stable_sha256_hex():
    assert hash_key("abc") == hash_key("abc")
    assert len(hash_key("abc")) == 64 and int(hash_key("abc"), 16) >= 0


def test_new_key_has_prefix_and_matching_hash():
    raw, prefix, digest = new_key()
    assert raw.startswith(f"ck_{prefix}_") and len(prefix) == 8
    assert digest == hash_key(raw)


def test_buckets():
    assert month_bucket(NOW) == "month:2026-11"
    assert minute_bucket(NOW) == "minute:2026-11-13T09:05"


def test_retry_after_counts_to_next_minute():
    assert retry_after(NOW) == 18
