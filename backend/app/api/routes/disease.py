from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.database.session import get_db
from app.models.disease_scan import DiseaseScan
from app.models.user import User
from app.schemas.disease import DiseaseScanCreate, DiseaseScanOut
from app.services.disease_service import list_scans, record_scan
from app.services.plant_disease_service import predict_disease

router = APIRouter(prefix="/disease/scans", tags=["disease detection"])


@router.post("/predict")
async def predict_scan(image: UploadFile = File(...)) -> dict:
    if image.content_type not in {"image/jpeg", "image/png", "image/webp"}:
        raise HTTPException(
            status_code=415,
            detail="Only JPEG, PNG, and WebP images are supported",
        )
    content = await image.read(8 * 1024 * 1024 + 1)
    if len(content) > 8 * 1024 * 1024:
        raise HTTPException(status_code=413, detail="Each image must be 8 MB or smaller")
    try:
        return predict_disease(content)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


def _serialize(scan: DiseaseScan) -> DiseaseScanOut:
    return DiseaseScanOut(
        id=scan.id,
        crop_id=scan.crop_id,
        disease_label=scan.disease_label,
        confidence=scan.confidence,
        remedy_summary=scan.remedy_summary,
        scanned_at=scan.scanned_at,
        user_id=scan.user_id,
    )


@router.post("", response_model=DiseaseScanOut, status_code=status.HTTP_201_CREATED)
def create_scan(
    payload: DiseaseScanCreate,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
) -> DiseaseScanOut:
    try:
        return _serialize(record_scan(db, user, payload))
    except PermissionError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc


@router.get("", response_model=list[DiseaseScanOut])
def scan_history(
    limit: int = Query(20, ge=1, le=100),
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
) -> list[DiseaseScanOut]:
    return [_serialize(scan) for scan in list_scans(db, user, limit)]
