from sqlalchemy import select

from app.partners.infrastructure.orm import UsageEvent


def test_partner_call_records_usage_event(client, auth, db):
    assert client.get("/v1/classes", headers=auth).status_code == 200
    events = db.scalars(select(UsageEvent)).all()
    assert [(e.endpoint, e.status) for e in events] == [("/v1/classes", 200)]


def test_rejected_key_records_nothing(client, db):
    assert client.get("/v1/classes", headers={"X-API-Key": "wrong"}).status_code == 401
    assert db.scalars(select(UsageEvent)).all() == []
