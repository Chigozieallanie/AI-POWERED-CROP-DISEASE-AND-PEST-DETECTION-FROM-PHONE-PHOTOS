from dataclasses import dataclass

CONTENT, MODEL = "content", "model"
CONTENT_PACK_NAME = "content"


@dataclass(frozen=True)
class PackInfo:
    id: int
    kind: str
    name: str
    version: str
    file: str
    sha256: str
    size_bytes: int
    min_app_version: str


def version_key(version: str) -> tuple[int, ...]:
    parts = []
    for part in version.split("."):
        if not part.isdigit():
            raise ValueError(f"Version must be dotted numbers: {version}")
        parts.append(int(part))
    return tuple(parts)


def pick_latest(packs: list[PackInfo], app_version: str) -> list[PackInfo]:
    """Newest pack of each kind and name that this app version can use."""
    current = version_key(app_version)
    best: dict[tuple[str, str], PackInfo] = {}
    for pack in packs:
        if version_key(pack.min_app_version) > current:
            continue
        key = (pack.kind, pack.name)
        if key not in best or version_key(pack.version) > version_key(best[key].version):
            best[key] = pack
    return sorted(best.values(), key=lambda pack: (pack.kind, pack.name))


def next_content_version(existing: list[str]) -> str:
    return str(max((int(v) for v in existing), default=0) + 1)


def content_pack_key(version: str) -> str:
    return f"packs/content/content-{version}.sqlite"


def model_pack_key(name: str, version: str) -> str:
    return f"packs/model/{name}-{version}.zip"


# Fields the API needs to load a model. A card without them would stop the API starting.
REQUIRED_CARD_FIELDS = ("name", "version", "input_size", "classes", "temperature", "thresholds")


def check_model(card: dict, actual_sha: str, model_label: str) -> None:
    for field in REQUIRED_CARD_FIELDS:
        if field not in card:
            raise ValueError(f"{model_label}: model card is missing {field}")
    version_key(card["version"])
    declared = card.get("sha256")
    if declared and declared != actual_sha:
        raise ValueError(f"{model_label} does not match the SHA-256 in its model card")
