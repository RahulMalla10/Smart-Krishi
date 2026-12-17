from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.disease_scan import DiseaseScan
from app.models.user import User
from app.schemas.disease import DiseaseScanCreate


def record_scan(
    db: Session,
    user: User,
    payload: DiseaseScanCreate,
) -> DiseaseScan:
    existing = db.scalar(select(DiseaseScan).where(DiseaseScan.id == payload.id))
    if existing is not None:
        if existing.user_id != user.id:
            raise PermissionError("Scan identifier is already in use")
        return existing
    scan = DiseaseScan(
        id=payload.id,
        user_id=user.id,
        crop_id=payload.crop_id,
        disease_label=payload.disease_label,
        confidence=payload.confidence,
        remedy_summary=payload.remedy_summary,
        scanned_at=payload.scanned_at,
    )
    db.add(scan)
    db.commit()
    db.refresh(scan)
    return scan


def list_scans(db: Session, user: User, limit: int) -> list[DiseaseScan]:
    return list(
        db.scalars(
            select(DiseaseScan)
            .where(DiseaseScan.user_id == user.id)
            .order_by(DiseaseScan.scanned_at.desc())
            .limit(limit)
        )
    )
