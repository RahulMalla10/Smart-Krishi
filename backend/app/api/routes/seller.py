from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.api.dependencies import require_roles
from app.database.session import get_db
from app.models.user import User
from app.schemas.marketplace import SellerDashboard
from app.services.marketplace_service import seller_dashboard

router = APIRouter(prefix="/seller", tags=["seller"])


@router.get("/analytics", response_model=SellerDashboard)
def analytics(
    db: Session = Depends(get_db),
    seller: User = Depends(require_roles("seller")),
) -> SellerDashboard:
    try:
        return SellerDashboard(**seller_dashboard(db, seller.id))
    except (ValueError, TypeError) as exc:
        raise HTTPException(status_code=500, detail="Could not build seller analytics") from exc
