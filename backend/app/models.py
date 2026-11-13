"""Old import path. Removed in task 10."""

import app.orm  # noqa: F401
from app.shared.domain.crop import Crop  # noqa: F401
from app.shared.infrastructure.orm_base import Base, enum_column  # noqa: F401
from app.partners.infrastructure.orm import KeyStatus, UpgradeStatus, Plan, Tenant, ApiKey, UsageCounter, UsageEvent, UpgradeRequest  # noqa: F401
from app.advisory.infrastructure.orm import ClassKind, PlaceType, ReviewStatus, ReportStatus, ProblemClass, Advice, Place, Report  # noqa: F401
from app.diagnosis.infrastructure.orm import DiagnosisLog, Contribution  # noqa: F401
from app.fieldwork.infrastructure.orm import WorkerRole, Worker, OtpCode, WorkerSession, Farmer, FarmerScan  # noqa: F401
from app.distribution.infrastructure.orm import ModelStatus, PackKind, ModelVersion, Pack  # noqa: F401
