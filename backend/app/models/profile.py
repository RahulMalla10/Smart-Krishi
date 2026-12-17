from sqlalchemy import Boolean, Float, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.database.base import Base


class FarmerProfile(Base):
    __tablename__ = "app_farmer_profiles"

    id: Mapped[str] = mapped_column(ForeignKey("app_users.id"), primary_key=True)
    full_name: Mapped[str | None] = mapped_column(String(160), nullable=True)
    district: Mapped[str | None] = mapped_column(String(100), nullable=True)
    municipality: Mapped[str | None] = mapped_column(String(100), nullable=True)
    land_size_ropani: Mapped[float | None] = mapped_column(Float, nullable=True)
    main_crops: Mapped[str] = mapped_column(Text, default="[]")
    preferred_language: Mapped[str] = mapped_column(String(2), default="ne")
    consent_location: Mapped[bool] = mapped_column(Boolean, default=False)
    consent_photos: Mapped[bool] = mapped_column(Boolean, default=False)
