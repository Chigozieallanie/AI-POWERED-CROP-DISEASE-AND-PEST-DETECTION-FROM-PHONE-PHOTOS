from pydantic import BaseModel


class PackOut(BaseModel):
    id: int
    kind: str
    name: str
    version: str
    sha256: str
    size_bytes: int
    download_url: str


class PacksOut(BaseModel):
    packs: list[PackOut]
