"""Staff commands. Run with: python -m app.cli <command> --help

The functions here are the composition root for the command line: each builds the
use case it needs. Tests call them too, so they return the stored rows.
"""

import argparse
from pathlib import Path

from sqlalchemy.orm import Session

import app.orm  # noqa: F401  Loads every table so cross-area relationships resolve.
from app.advisory.infrastructure.seed import add_places, seed_content
from app.distribution.application.publish import PublishContent, PublishModel
from app.distribution.infrastructure.files import LocalContentFiles, LocalModelFiles
from app.distribution.infrastructure.orm import Pack
from app.distribution.infrastructure.repositories import DistributionUnitOfWork
from app.fieldwork.application.workers import AddWorker
from app.fieldwork.domain.phone import normalise_phone
from app.fieldwork.infrastructure.orm import Worker, WorkerRole
from app.fieldwork.infrastructure.repositories import FieldworkUnitOfWork
from app.partners.application.keys import IssueKey
from app.partners.infrastructure.repositories import PartnersUnitOfWork, SqlTenants
from app.partners.infrastructure.seed import seed_plans
from app.shared.infrastructure.config import Settings, get_settings
from app.shared.infrastructure.db import SessionLocal
from app.shared.infrastructure.storage import LocalStorage
from app.wiring import AdvisoryContent, PartnerOrganisations


def seed(db: Session, content_dir: Path) -> None:
    """Load plans, classes, advice and, on an empty database, the sample places."""
    seed_plans(db, content_dir)
    seed_content(db, content_dir)
    db.commit()


def import_places(db: Session, path: Path) -> int:
    count = add_places(db, path)
    db.commit()
    return count


def create_key(db: Session, slug: str, name: str | None, plan_name: str) -> str:
    try:
        return IssueKey(PartnersUnitOfWork(db))(slug, name, plan_name)
    except ValueError as error:
        raise SystemExit(str(error)) from error


def create_worker(db: Session, slug: str, phone: str, name: str, role: str) -> Worker:
    tenant_id = SqlTenants(db).id_by_slug(slug)
    if tenant_id is None:
        raise SystemExit(f"Unknown organisation: {slug}. Create it with create-key first.")
    country = get_settings().default_country_code
    add = AddWorker(FieldworkUnitOfWork(db, PartnerOrganisations(db)), lambda raw: normalise_phone(raw, country))
    return db.get(Worker, add(tenant_id, phone, name, role))


def publish_content_pack(db: Session, settings: Settings) -> Pack:
    files = LocalContentFiles(LocalStorage(settings.storage_dir), AdvisoryContent(db))
    return db.get(Pack, PublishContent(DistributionUnitOfWork(db), files)().id)


def publish_model(db: Session, settings: Settings, source: Path, min_app_version: str = "0.0.0") -> Pack:
    """Install a trained model for the API and publish it as a pack for phones."""
    files = LocalModelFiles(LocalStorage(settings.storage_dir), settings.model_dir)
    return db.get(Pack, PublishModel(DistributionUnitOfWork(db), files)(source, min_app_version).id)


def main() -> None:
    parser = argparse.ArgumentParser(prog="app.cli")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("seed", help="Load plans, classes, advice and sample places")
    commands.add_parser("publish-content", help="Build a content pack from the database")

    places = commands.add_parser("import-places", help="Add places from a CSV file")
    places.add_argument("path", type=Path)

    key = commands.add_parser("create-key", help="Create an API key, and the organisation if new")
    key.add_argument("--slug", required=True)
    key.add_argument("--name")
    key.add_argument("--plan", default="free")

    worker = commands.add_parser("create-worker", help="Add a paid-tier worker who signs in by phone")
    worker.add_argument("--slug", required=True)
    worker.add_argument("--phone", required=True)
    worker.add_argument("--name", required=True)
    worker.add_argument("--role", choices=[r.value for r in WorkerRole], default="worker")

    model = commands.add_parser("publish-model", help="Install and publish a trained model")
    model.add_argument("path", type=Path)
    model.add_argument("--min-app-version", default="0.0.0")

    args = parser.parse_args()
    settings = get_settings()
    with SessionLocal() as db:
        if args.command == "seed":
            seed(db, settings.content_dir)
            print("Seed complete.")
        elif args.command == "publish-content":
            print(f"Published content pack {publish_content_pack(db, settings).version}.")
        elif args.command == "import-places":
            print(f"Imported {import_places(db, args.path)} places.")
        elif args.command == "create-key":
            print(create_key(db, args.slug, args.name, args.plan))
        elif args.command == "create-worker":
            created = create_worker(db, args.slug, args.phone, args.name, args.role)
            print(f"Added {created.name} ({created.phone}) as {created.role.value}.")
        elif args.command == "publish-model":
            pack = publish_model(db, settings, args.path, args.min_app_version)
            print(f"Published {pack.name} {pack.version}. Restart the API to load it.")


if __name__ == "__main__":
    main()
