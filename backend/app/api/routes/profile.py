from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.database.session import get_db
from app.models.user import User
from app.schemas.auth import ProfileUpdate
from app.schemas.profile import ProfileOut
from app.services.profile_service import get_profile, update_profile

router = APIRouter(prefix="/profile", tags=["profile"])


@router.get("", response_model=ProfileOut)
def read_profile(
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
) -> ProfileOut:
    return ProfileOut(**get_profile(db, user))


@router.patch("", response_model=ProfileOut)
def write_profile(
    payload: ProfileUpdate,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
) -> ProfileOut:
    return ProfileOut(
        **update_profile(db, user, payload.model_dump(exclude_unset=True))
    )
