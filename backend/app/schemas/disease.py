from datetime import datetime

from pydantic import BaseModel, Field


class DiseaseScanCreate(BaseModel):
    id: str
    crop_id: str = Field(min_length=1, max_length=100)
    disease_label: str = Field(min_length=1, max_length=160)
    confidence: float = Field(ge=0, le=1)
    remedy_summary: str | None = Field(default=None, max_length=4000)
    scanned_at: datetime | None = None


class DiseaseScanOut(DiseaseScanCreate):
    user_id: str
