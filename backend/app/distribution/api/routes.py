from typing import Annotated

from fastapi import APIRouter, Depends, Query
from fastapi.responses import FileResponse
from sqlalchemy.orm import Session

from app.distribution.api.schemas import PackOut, PacksOut
from app.distribution.application.publish import LatestPacks
from app.distribution.infrastructure.repositories import (
    DistributionUnitOfWork,
    SqlPacks,
)
from app.shared.api.rate_limit import rate_limited
from app.shared.domain.errors import NotFound
from app.shared.infrastructure.config import Settings, get_settings
from app.shared.infrastructure.db import get_db
from app.shared.infrastructure.storage import LocalStorage

router = APIRouter(prefix="/app/v1", tags=["Mobile app"], dependencies=[Depends(rate_limited)])


@router.get("/packs/latest", response_model=PacksOut)
def packs_latest(
    app_version: Annotated[str, Query(pattern=r"^\d+(\.\d+)*$", max_length=32)],
    db: Session = Depends(get_db),
) -> PacksOut:
    return PacksOut(
        packs=[
            PackOut(
                id=pack.id,
                kind=pack.kind,
                name=pack.name,
                version=pack.version,
                sha256=pack.sha256,
                size_bytes=pack.size_bytes,
                download_url=f"/app/v1/packs/{pack.id}/download",
            )
            for pack in LatestPacks(DistributionUnitOfWork(db))(app_version)
        ]
    )


@router.get("/packs/{pack_id}/download")
def pack_download(
    pack_id: int,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> FileResponse:
    pack = SqlPacks(db).get(pack_id)
    path = LocalStorage(settings.storage_dir).path(pack.file) if pack else None
    if path is None or not path.is_file():
        raise NotFound("not_found", "That pack does not exist.")
    return FileResponse(
        path,
        media_type="application/octet-stream",
        filename=path.name,
        headers={"X-Content-SHA256": pack.sha256},
    )
