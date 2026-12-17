from pydantic import BaseModel


class ProfileOut(BaseModel):
    id: str
    phone: str
    full_name: str | None
    district: str | None
    municipality: str | None
    land_size_ropani: float | None
    main_crops: list[str]
    preferred_language: str
    consent_location: bool
    consent_photos: bool
