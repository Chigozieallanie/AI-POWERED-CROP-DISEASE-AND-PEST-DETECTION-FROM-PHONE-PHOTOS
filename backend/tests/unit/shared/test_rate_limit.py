from app.shared.api.rate_limit import IpRateLimiter


def test_limiter_allows_up_to_limit_per_ip():
    limiter = IpRateLimiter(2)
    assert limiter.allow("1.1.1.1")
    assert limiter.allow("1.1.1.1")
    assert not limiter.allow("1.1.1.1")
    assert limiter.allow("2.2.2.2")
