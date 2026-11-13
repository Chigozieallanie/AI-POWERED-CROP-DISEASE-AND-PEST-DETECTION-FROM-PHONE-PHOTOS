"""Tables for problem classes, advice, help places and place reports."""

from datetime import date, datetime
from enum import StrEnum

from sqlalchemy import (
    JSON,
    BigInteger,
    Boolean,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.shared.domain.crop import Crop
from app.shared.infrastructure.orm_base import Base, enum_column


class ClassKind(StrEnum):
    disease = "disease"
    pest = "pest"
    healthy = "healthy"


class PlaceType(StrEnum):
    dealer = "dealer"
    clean_cuttings = "clean_cuttings"
    extension_office = "extension_office"


class ReviewStatus(StrEnum):
    unreviewed = "unreviewed"
    reviewed = "reviewed"


class ReportStatus(StrEnum):
    open = "open"
    resolved = "resolved"


class ProblemClass(Base):
    __tablename__ = "classes"

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    crop: Mapped[Crop] = mapped_column(enum_column(Crop))
    kind: Mapped[ClassKind] = mapped_column(enum_column(ClassKind))
    name: Mapped[str] = mapped_column(String(200))
    technical_name: Mapped[str | None] = mapped_column(String(200))
    referral_type: Mapped[PlaceType | None] = mapped_column(enum_column(PlaceType))

    def __str__(self) -> str:
        return self.id


class Advice(Base):
    __tablename__ = "advice"
    __table_args__ = (UniqueConstraint("class_id", "language"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    class_id: Mapped[str] = mapped_column(ForeignKey("classes.id", ondelete="CASCADE"))
    language: Mapped[str] = mapped_column(String(8), default="en")
    steps_now: Mapped[list] = mapped_column(JSON, default=list)
    prevention: Mapped[list] = mapped_column(JSON, default=list)
    do_not: Mapped[list] = mapped_column(JSON, default=list)
    safety: Mapped[list] = mapped_column(JSON, default=list)
    review_status: Mapped[ReviewStatus] = mapped_column(
        enum_column(ReviewStatus), default=ReviewStatus.unreviewed
    )
    reviewer: Mapped[str | None] = mapped_column(String(200))
    reviewed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    problem_class: Mapped[ProblemClass] = relationship(lazy="joined")

    def __str__(self) -> str:
        return f"{self.class_id} ({self.language})"


class Place(Base):
    """A help location. The PostGIS `location` column is generated in the migration."""

    __tablename__ = "places"

    id: Mapped[int] = mapped_column(primary_key=True)
    type: Mapped[PlaceType] = mapped_column(enum_column(PlaceType))
    name: Mapped[str] = mapped_column(String(200))
    phone: Mapped[str | None] = mapped_column(String(32))
    latitude: Mapped[float] = mapped_column(Float)
    longitude: Mapped[float] = mapped_column(Float)
    district: Mapped[str] = mapped_column(String(100))
    landmark: Mapped[str | None] = mapped_column(String(200))
    hours: Mapped[str | None] = mapped_column(String(100))
    stocks: Mapped[str | None] = mapped_column(Text)
    certified: Mapped[bool] = mapped_column(Boolean, default=False)
    last_checked: Mapped[date | None] = mapped_column(Date)
    source: Mapped[str | None] = mapped_column(String(200))
    # A place counts as sample data until someone has confirmed it.
    is_sample: Mapped[bool] = mapped_column(Boolean, default=True)

    def __str__(self) -> str:
        return self.name


class Report(Base):
    __tablename__ = "reports"

    id: Mapped[int] = mapped_column(primary_key=True)
    place_id: Mapped[int] = mapped_column(ForeignKey("places.id", ondelete="CASCADE"))
    message: Mapped[str] = mapped_column(Text)
    status: Mapped[ReportStatus] = mapped_column(enum_column(ReportStatus), default=ReportStatus.open)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
