import re
from typing import Literal

from pydantic import BaseModel, EmailStr, Field, field_validator, model_validator


class OtpRequest(BaseModel):
    phone: str = Field(min_length=8, max_length=20)


class RegisterRequest(BaseModel):
    full_name: str = Field(min_length=2, max_length=160)
    email: EmailStr
    phone: str = Field(min_length=8, max_length=20)
    password: str = Field(min_length=8, max_length=128)
    confirm_password: str = Field(min_length=8, max_length=128)
    role: Literal["buyer", "seller"]
    shop_name: str | None = Field(default=None, max_length=160)
    pan_number: str | None = Field(default=None, max_length=9)

    @field_validator("email", mode="after")
    @classmethod
    def normalize_email(cls, value: EmailStr) -> str:
        return str(value).strip().lower()

    @field_validator("full_name", "phone", mode="before")
    @classmethod
    def trim_required_text(cls, value: object) -> object:
        return value.strip() if isinstance(value, str) else value

    @field_validator("shop_name", mode="before")
    @classmethod
    def normalize_shop_name(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip() or None
        return value

    @field_validator("pan_number", mode="before")
    @classmethod
    def normalize_pan(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip()
        return value

    @field_validator("password")
    @classmethod
    def validate_password_strength(cls, value: str) -> str:
        if not (
            re.search(r"[a-z]", value)
            and re.search(r"[A-Z]", value)
            and re.search(r"\d", value)
            and re.search(r"[^A-Za-z0-9]", value)
        ):
            raise ValueError(
                "Use at least one lowercase letter, uppercase letter, number, and symbol"
            )
        return value

    @model_validator(mode="after")
    def validate_registration(self) -> "RegisterRequest":
        if self.password != self.confirm_password:
            raise ValueError("Passwords do not match")
        if len(self.full_name) < 2:
            raise ValueError("Enter your full name")
        if self.role == "seller":
            if not self.shop_name or len(self.shop_name) < 2:
                raise ValueError("Enter a shop name")
            if self.pan_number is None or re.fullmatch(r"\d{9}", self.pan_number) is None:
                raise ValueError("PAN number must contain exactly 9 digits")
        elif self.shop_name is not None or self.pan_number is not None:
            raise ValueError("Shop details are only valid for seller registration")
        return self


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)

    @field_validator("email", mode="after")
    @classmethod
    def normalize_email(cls, value: EmailStr) -> str:
        return str(value).strip().lower()


class RoleSwitchRequest(BaseModel):
    role: Literal["buyer", "seller"]
    email: EmailStr | None = None
    shop_name: str | None = Field(default=None, max_length=160)
    pan_number: str | None = Field(default=None, max_length=9)

    @field_validator("email", mode="after")
    @classmethod
    def normalize_email(cls, value: EmailStr | None) -> str | None:
        return str(value).strip().lower() if value is not None else None

    @field_validator("shop_name", mode="before")
    @classmethod
    def normalize_shop_name(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip() or None
        return value

    @field_validator("pan_number", mode="before")
    @classmethod
    def normalize_pan(cls, value: object) -> object:
        if isinstance(value, str):
            return value.strip()
        return value

    @model_validator(mode="after")
    def validate_seller_details(self) -> "RoleSwitchRequest":
        if self.role == "seller":
            if not self.shop_name or len(self.shop_name) < 2:
                raise ValueError("Enter a shop name")
            if self.pan_number is None or re.fullmatch(r"\d{9}", self.pan_number) is None:
                raise ValueError("PAN number must contain exactly 9 digits")
        return self


class EmailVerificationRequest(BaseModel):
    email: EmailStr
    code: str = Field(pattern=r"^\d{6}$")

    @field_validator("email", mode="after")
    @classmethod
    def normalize_email(cls, value: EmailStr) -> str:
        return str(value).strip().lower()


class ResendVerificationRequest(BaseModel):
    email: EmailStr

    @field_validator("email", mode="after")
    @classmethod
    def normalize_email(cls, value: EmailStr) -> str:
        return str(value).strip().lower()


class OtpRequested(BaseModel):
    detail: str


class OtpVerify(BaseModel):
    phone: str = Field(min_length=8, max_length=20)
    code: str = Field(min_length=4, max_length=8)
    role: Literal["buyer", "seller"] = "buyer"


class UserSummary(BaseModel):
    id: str
    phone: str | None
    email: str | None = None
    full_name: str | None = None
    role: Literal["buyer", "seller"]
    email_verified: bool = False
    shop_name: str | None = None


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int
    user: UserSummary


class RefreshRequest(BaseModel):
    refresh_token: str = Field(min_length=32, max_length=256)


class RoleUpdate(BaseModel):
    role: Literal["buyer", "seller"]


class VerificationPending(BaseModel):
    detail: str


class ProfileUpdate(BaseModel):
    full_name: str | None = Field(default=None, max_length=160)
    district: str | None = Field(default=None, max_length=100)
    municipality: str | None = Field(default=None, max_length=100)
    land_size_ropani: float | None = Field(default=None, ge=0, le=100000)
    main_crops: list[str] | None = None
    preferred_language: Literal["ne", "en"] | None = None
    consent_location: bool | None = None
    consent_photos: bool | None = None
