from fastapi import Depends
from sqlalchemy.orm import Session

from app.advisory.infrastructure.queries import referral_types
from app.shared.infrastructure.db import get_db


def get_referrals(db: Session = Depends(get_db)) -> dict[str, str | None]:
    return referral_types(db)
