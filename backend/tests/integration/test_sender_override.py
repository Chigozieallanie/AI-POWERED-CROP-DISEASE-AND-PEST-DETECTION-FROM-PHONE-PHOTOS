from app.cli import create_key, create_worker
from app.fieldwork.api.deps import get_sender
from app.fieldwork.domain.phone import normalise_phone


class FakeSender:
    def __init__(self) -> None:
        self.sent: list[tuple[str, str]] = []

    def send(self, phone: str, code: str) -> None:
        self.sent.append((phone, code))


def test_override_receives_code(client, db):
    create_key(db, "acme", "Acme Agri", "starter")
    create_worker(db, "acme", "0772123456", "Amina", "worker")
    fake = FakeSender()
    client.app.dependency_overrides[get_sender] = lambda: fake
    try:
        response = client.post("/app/v1/auth/request-code", json={"phone": "0772 123 456"})
    finally:
        client.app.dependency_overrides.clear()
    assert response.status_code == 202
    [(phone, code)] = fake.sent
    assert phone == normalise_phone("0772123456", "256") and len(code) == 6 and code.isdigit()
