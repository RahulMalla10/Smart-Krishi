from collections.abc import Generator

import pytest
from fastapi.testclient import TestClient
from pydantic import SecretStr
from sqlalchemy import create_engine
from sqlalchemy.orm import Session, sessionmaker
from sqlalchemy.pool import StaticPool

from app.api.dependencies import get_db
from app.core.config import Settings, get_settings
from app.database.base import Base
from app.main import app
from app.models import disease_scan, marketplace, profile, user  # noqa: F401
from app.models.user import User
from app.services.auth_service import issue_token_pair, normalize_phone


@pytest.fixture
def client(tmp_path) -> Generator[TestClient, None, None]:
    engine = create_engine(
        "sqlite://",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    Base.metadata.create_all(bind=engine)
    test_session = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)

    def override_db() -> Generator[Session, None, None]:
        db = test_session()
        try:
            yield db
        finally:
            db.close()

    settings = Settings(
        app_env="test",
        secret_key=SecretStr("test-secret-key-is-at-least-thirty-two"),
        otp_dev_code="246810",
        upload_directory=tmp_path / "uploads",
    )
    app.dependency_overrides[get_db] = override_db
    app.dependency_overrides[get_settings] = lambda: settings
    test_client = TestClient(app)
    yield test_client
    test_client.close()
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()


def authenticate(client: TestClient, phone: str, role: str) -> str:
    if role == "seller":
        db_generator = app.dependency_overrides[get_db]()
        db = next(db_generator)
        try:
            normalized = normalize_phone(phone)
            account = User(
                phone=normalized,
                email=f"seller-{normalized[1:]}@example.test",
                full_name="Test Seller",
                role="seller",
                email_verified=True,
                shop_name="Test Shop",
                pan_number="123456789",
            )
            db.add(account)
            db.commit()
            db.refresh(account)
            settings = app.dependency_overrides[get_settings]()
            access_token, _ = issue_token_pair(db, account, settings)
            return access_token
        finally:
            db_generator.close()

    requested = client.post("/api/v1/auth/otp/request", json={"phone": phone})
    assert requested.status_code == 202
    verified = client.post(
        "/api/v1/auth/otp/verify",
        json={"phone": phone, "code": "246810", "role": role},
    )
    assert verified.status_code == 200
    return verified.json()["access_token"]
