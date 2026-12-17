from functools import lru_cache
from pathlib import Path

from pydantic import AliasChoices, Field, SecretStr, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

ESEWA_UAT_SECRET_KEY = "8gBm/:&EnhH.1/q"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_env: str = "development"
    secret_key: SecretStr = Field(
        default=SecretStr("development-only-change-me-32-characters"),
        min_length=32,
    )
    database_url: str = "sqlite:///./smartkrishi.db"
    cors_origins: str = "http://localhost:3000,http://localhost:5173"
    jwt_access_token_expire_minutes: int = Field(default=15, gt=0, le=1440)
    jwt_refresh_token_expire_days: int = Field(default=30, gt=0, le=365)
    otp_provider: str = "console"
    otp_dev_code: str | None = None
    twilio_account_sid: str = ""
    twilio_auth_token: SecretStr = SecretStr("")
    twilio_verify_service_sid: str = ""
    smtp_host: str = "smtp.gmail.com"
    smtp_port: int = Field(default=587, ge=1, le=65535)
    smtp_username: str = Field(
        default="",
        validation_alias=AliasChoices("SMTP_USERNAME", "SMTP_USER"),
    )
    smtp_password: SecretStr = SecretStr("")
    smtp_from_email: str = ""
    smtp_use_tls: bool = True
    upload_directory: Path = Path("./uploads")
    public_api_base_url: str = "http://127.0.0.1:8000"
    openweather_api_key: SecretStr = SecretStr("")
    esewa_product_code: str = "EPAYTEST"
    esewa_secret_key: SecretStr = SecretStr("")
    esewa_form_url: str = "https://rc-epay.esewa.com.np/api/epay/main/v2/form"
    esewa_status_url: str = "https://rc.esewa.com.np/api/epay/transaction/status/"

    @model_validator(mode="after")
    def validate_auth_configuration(self) -> "Settings":
        if self.otp_provider not in {"console", "twilio"}:
            raise ValueError("OTP_PROVIDER must be 'console' or 'twilio'")
        if not self.smtp_use_tls:
            raise ValueError("SMTP_USE_TLS must be enabled")
        esewa_key = self.esewa_secret_key.get_secret_value()
        if self.app_env == "production" and (
            not esewa_key or esewa_key == ESEWA_UAT_SECRET_KEY
        ):
            raise ValueError("Production requires a merchant ESEWA_SECRET_KEY")
        if self.app_env != "production" and not esewa_key:
            self.esewa_secret_key = SecretStr(ESEWA_UAT_SECRET_KEY)
        if self.app_env == "production":
            if self.otp_provider != "twilio":
                raise ValueError("Production requires OTP_PROVIDER=twilio")
            if not all(
                (
                    self.twilio_account_sid,
                    self.twilio_auth_token.get_secret_value(),
                    self.twilio_verify_service_sid,
                )
            ):
                raise ValueError("Production requires complete Twilio Verify configuration")
            if self.secret_key.get_secret_value().startswith("development-"):
                raise ValueError("Production requires a unique SECRET_KEY")
            if not self.public_api_base_url.startswith("https://"):
                raise ValueError("Production requires an HTTPS PUBLIC_API_BASE_URL")
            if not all(
                (
                    self.smtp_host,
                    self.smtp_username,
                    self.smtp_password.get_secret_value(),
                )
            ):
                raise ValueError("Production requires complete SMTP configuration")
        return self

    @property
    def allowed_origins(self) -> list[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
