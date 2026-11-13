"""Tables for the diagnosis log and photo contributions."""

from datetime import datetime

from sqlalchemy import (
    BigInteger,
    DateTime,
    ForeignKey,
    String,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.shared.domain.crop import Crop
from app.shared.infrastructure.orm_base import Base, enum_column


class DiagnosisLog(Base):
    """Holds no images and no coordinates, by design."""

    __tablename__ = "diagnosis_log"

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True)
    tenant_id: Mapped[int] = mapped_column(ForeignKey("tenants.id", ondelete="CASCADE"))
    crop: Mapped[Crop] = mapped_column(enum_column(Crop))
    verdict: Mapped[str] = mapped_column(String(32))
    model_version: Mapped[str] = mapped_column(String(32))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class Contribution(Base):
    __tablename__ = "contributions"

    id: Mapped[int] = mapped_column(primary_key=True)
    consent_version: Mapped[str] = mapped_column(String(32))
    crop: Mapped[Crop] = mapped_column(enum_column(Crop))
    predicted_class: Mapped[str | None] = mapped_column(String(64))
    file: Mapped[str] = mapped_column(String(500))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
