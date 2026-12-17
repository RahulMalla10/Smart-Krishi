import json

from sqlalchemy.orm import Session

from app.models.profile import FarmerProfile
from app.models.user import User


def get_profile(db: Session, user: User) -> dict[str, object]:
    profile = db.get(FarmerProfile, user.id)
    if profile is None:
        profile = FarmerProfile(id=user.id)
        db.add(profile)
        db.commit()
        db.refresh(profile)
    return serialize_profile(profile, user)


def update_profile(
    db: Session,
    user: User,
    changes: dict[str, object],
) -> dict[str, object]:
    get_profile(db, user)
    profile = db.get(FarmerProfile, user.id)
    if profile is None:
        raise RuntimeError("Profile could not be initialized")
    for field, value in changes.items():
        if field == "main_crops" and value is not None:
            setattr(profile, field, json.dumps(value))
        elif value is not None:
            setattr(profile, field, value)
    db.commit()
    db.refresh(profile)
    return serialize_profile(profile, user)


def serialize_profile(profile: FarmerProfile, user: User) -> dict[str, object]:
    return {
        "id": user.id,
        "phone": user.phone,
        "full_name": profile.full_name,
        "district": profile.district,
        "municipality": profile.municipality,
        "land_size_ropani": profile.land_size_ropani,
        "main_crops": json.loads(profile.main_crops),
        "preferred_language": profile.preferred_language,
        "consent_location": profile.consent_location,
        "consent_photos": profile.consent_photos,
    }
