import asyncio
import base64
import hashlib
import hmac
import json
from datetime import datetime, timedelta, timezone
from urllib.parse import urlparse

import pytest
import httpx
from fastapi.testclient import TestClient
from pydantic import SecretStr
from sqlalchemy import select

from app.api.dependencies import get_db
from app.core.config import Settings
from app.models.user import SellerEmailVerification
from app.models.marketplace import Order
from app.services.email_service import send_seller_verification_email
from app.services.marketplace_service import decode_esewa_return, esewa_checkout_fields
from app.services.news_service import parse_feed
from tests.conftest import app, authenticate

STRONG_PASSWORD = "StrongPassw0rd!"


def test_disease_prediction_endpoint_accepts_an_image(
    client: TestClient,
    monkeypatch,
) -> None:
    monkeypatch.setattr(
        "app.api.routes.disease.predict_disease",
        lambda _: {
            "class_name": "RICE_LEAF_BLAST",
            "plant": "Rice",
            "disease": "Leaf blast",
            "confidence": 0.91,
        },
    )

    response = client.post(
        "/api/v1/disease/scans/predict",
        files={"image": ("leaf.jpg", b"valid-image-bytes", "image/jpeg")},
    )

    assert response.status_code == 200
    assert response.json()["class_name"] == "RICE_LEAF_BLAST"
    assert response.json()["confidence"] == 0.91


def test_smtp_configuration_accepts_user_alias_and_requires_tls() -> None:
    settings = Settings(
        _env_file=None,
        app_env="test",
        secret_key=SecretStr("test-secret-key-is-at-least-thirty-two"),
        SMTP_USER="sender@example.com",
        SMTP_PASSWORD="test-app-password",
        SMTP_FROM_EMAIL="sender@example.com",
        SMTP_USE_TLS=True,
    )

    assert settings.smtp_username == "sender@example.com"
    assert settings.smtp_from_email == "sender@example.com"
    assert settings.smtp_use_tls is True
    with pytest.raises(ValueError, match="SMTP_USE_TLS must be enabled"):
        Settings(
            _env_file=None,
            app_env="test",
            secret_key=SecretStr("test-secret-key-is-at-least-thirty-two"),
            SMTP_USE_TLS=False,
        )


def test_seller_verification_email_contains_code_without_browser_link(
    monkeypatch,
) -> None:
    messages = []

    async def capture_to_thread(_function, message, *_args) -> None:
        messages.append(message)

    monkeypatch.setattr(
        "app.services.email_service.asyncio.to_thread",
        capture_to_thread,
    )
    settings = Settings(
        _env_file=None,
        app_env="test",
        secret_key=SecretStr("test-secret-key-is-at-least-thirty-two"),
        SMTP_USER="sender@example.com",
        SMTP_PASSWORD="test-app-password",
        SMTP_FROM_EMAIL="sender@example.com",
        SMTP_USE_TLS=True,
    )

    asyncio.run(
        send_seller_verification_email(
            "seller@example.com",
            "123456",
            settings,
        )
    )

    assert len(messages) == 1
    content = messages[0].get_content()
    assert "123456" in content
    assert "24 hours" in content
    assert "http://" not in content
    assert "https://" not in content


def _latest_verification(client: TestClient, email: str) -> SellerEmailVerification:
    db_generator = app.dependency_overrides[get_db]()
    db = next(db_generator)
    try:
        verification = db.scalar(
            select(SellerEmailVerification)
            .where(SellerEmailVerification.email == email)
            .order_by(SellerEmailVerification.created_at.desc())
            .limit(1)
        )
        assert verification is not None
        return verification
    finally:
        db_generator.close()


def _expire_latest_verification(client: TestClient, email: str) -> None:
    db_generator = app.dependency_overrides[get_db]()
    db = next(db_generator)
    try:
        verification = db.scalar(
            select(SellerEmailVerification)
            .where(SellerEmailVerification.email == email)
            .order_by(SellerEmailVerification.created_at.desc())
            .limit(1)
        )
        assert verification is not None
        verification.expires_at = datetime.now(timezone.utc) - timedelta(minutes=1)
        verification.created_at = datetime.now(timezone.utc) - timedelta(minutes=2)
        db.commit()
    finally:
        db_generator.close()


def _age_latest_verification(client: TestClient, email: str) -> None:
    verification = _latest_verification(client, email)
    db_generator = app.dependency_overrides[get_db]()
    db = next(db_generator)
    try:
        stored = db.get(SellerEmailVerification, verification.code_hash)
        assert stored is not None
        stored.created_at = datetime.now(timezone.utc) - timedelta(minutes=2)
        db.commit()
    finally:
        db_generator.close()


def test_buyer_registration_login_and_duplicate_protection(client: TestClient) -> None:
    registration = client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Buyer Example",
            "email": "Buyer@example.com",
            "phone": "9812345684",
            "password": STRONG_PASSWORD,
            "confirm_password": STRONG_PASSWORD,
            "role": "buyer",
        },
    )
    assert registration.status_code == 200
    assert registration.json()["user"]["email"] == "buyer@example.com"
    assert registration.json()["user"]["role"] == "buyer"

    login = client.post(
        "/api/v1/auth/login",
        json={"email": "BUYER@example.com", "password": STRONG_PASSWORD},
    )
    assert login.status_code == 200
    user_id = login.json()["user"]["id"]
    current = client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {login.json()['access_token']}"},
    )
    assert current.json()["id"] == user_id

    duplicate = client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Another Buyer",
            "email": "buyer@example.com",
            "phone": "9812345685",
            "password": STRONG_PASSWORD,
            "confirm_password": STRONG_PASSWORD,
            "role": "buyer",
        },
    )
    assert duplicate.status_code == 409
    assert duplicate.json()["detail"] == "Unable to register with the provided details"

    wrong_password = client.post(
        "/api/v1/auth/login",
        json={"email": "buyer@example.com", "password": "WrongPassword123!"},
    )
    assert wrong_password.status_code == 401


def test_registration_accepts_eight_character_password_and_rejects_seven(
    client: TestClient,
) -> None:
    accepted = client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Eight Character",
            "email": "eight@example.com",
            "phone": "+9779812345691",
            "password": "Abcdef1!",
            "confirm_password": "Abcdef1!",
            "role": "buyer",
        },
    )
    assert accepted.status_code == 200
    assert accepted.json()["user"]["phone"] == "+9779812345691"

    rejected = client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Seven Character",
            "email": "seven@example.com",
            "phone": "9812345692",
            "password": "Abcde1!",
            "confirm_password": "Abcde1!",
            "role": "buyer",
        },
    )
    assert rejected.status_code == 422


def test_seller_registration_requires_single_use_email_verification(
    client: TestClient,
    monkeypatch,
) -> None:
    delivered: list[tuple[str, str]] = []

    async def capture_email(email: str, code: str, _settings: Settings) -> None:
        delivered.append((email, code))

    monkeypatch.setattr(
        "app.services.account_service.send_seller_verification_email",
        capture_email,
    )
    registration = client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Seller Example",
            "email": "seller@example.com",
            "phone": "9812345686",
            "password": STRONG_PASSWORD,
            "confirm_password": STRONG_PASSWORD,
            "role": "seller",
            "shop_name": "Green Shop",
            "pan_number": "123456789",
        },
    )
    assert registration.status_code == 202
    assert len(delivered) == 1
    assert client.post(
        "/api/v1/auth/login",
        json={"email": "seller@example.com", "password": STRONG_PASSWORD},
    ).status_code == 401

    code = delivered[0][1]
    assert len(code) == 6 and code.isdigit()
    verification = _latest_verification(client, "seller@example.com")
    remaining = verification.expires_at.replace(tzinfo=timezone.utc) - datetime.now(
        timezone.utc
    )
    assert timedelta(hours=23, minutes=59) < remaining <= timedelta(days=1)
    wrong_code = "000000" if code != "000000" else "000001"
    invalid = client.post(
        "/api/v1/auth/email/verify",
        json={"email": "seller@example.com", "code": wrong_code},
    )
    assert invalid.status_code == 400
    cooldown = client.post(
        "/api/v1/auth/email/resend",
        json={"email": "seller@example.com"},
    )
    assert cooldown.status_code == 202
    assert len(delivered) == 1
    _expire_latest_verification(client, "seller@example.com")
    expired = client.post(
        "/api/v1/auth/email/verify",
        json={"email": "seller@example.com", "code": code},
    )
    assert expired.status_code == 400

    resent = client.post(
        "/api/v1/auth/email/resend",
        json={"email": "SELLER@example.com"},
    )
    assert resent.status_code == 202
    assert len(delivered) == 2
    assert client.post(
        "/api/v1/auth/email/verify",
        json={"email": "seller@example.com", "code": code},
    ).status_code == 400

    verified = client.post(
        "/api/v1/auth/email/verify",
        json={"email": "seller@example.com", "code": delivered[1][1]},
    )
    assert verified.status_code == 200
    assert verified.json()["user"]["role"] == "seller"
    assert verified.json()["user"]["email_verified"] is True
    assert verified.json()["user"]["shop_name"] == "Green Shop"
    assert client.post(
        "/api/v1/auth/email/verify",
        json={"email": "seller@example.com", "code": delivered[1][1]},
    ).status_code == 400


def test_email_verification_sends_are_limited_per_email_per_day(
    client: TestClient,
    monkeypatch,
) -> None:
    delivered: list[str] = []

    async def capture_email(_email: str, code: str, _settings: Settings) -> None:
        delivered.append(code)

    monkeypatch.setattr(
        "app.services.account_service.send_seller_verification_email",
        capture_email,
    )
    registration = client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Limited Seller",
            "email": "limited@example.com",
            "phone": "9812345685",
            "password": STRONG_PASSWORD,
            "confirm_password": STRONG_PASSWORD,
            "role": "seller",
            "shop_name": "Limited Shop",
            "pan_number": "123456789",
        },
    )
    assert registration.status_code == 202
    assert len(delivered) == 1

    for _ in range(2):
        _age_latest_verification(client, "limited@example.com")
        resent = client.post(
            "/api/v1/auth/email/resend",
            json={"email": "limited@example.com"},
        )
        assert resent.status_code == 202
    assert len(delivered) == 3

    _age_latest_verification(client, "limited@example.com")
    limited = client.post(
        "/api/v1/auth/email/resend",
        json={"email": "limited@example.com"},
    )
    assert limited.status_code == 202
    assert len(delivered) == 3


def test_email_verification_code_is_locked_after_five_wrong_attempts(
    client: TestClient,
    monkeypatch,
) -> None:
    delivered: list[str] = []

    async def capture_email(_email: str, code: str, _settings: Settings) -> None:
        delivered.append(code)

    monkeypatch.setattr(
        "app.services.account_service.send_seller_verification_email",
        capture_email,
    )
    registration = client.post(
        "/api/v1/auth/register",
        json={
            "full_name": "Locked Seller",
            "email": "locked@example.com",
            "phone": "9812345686",
            "password": STRONG_PASSWORD,
            "confirm_password": STRONG_PASSWORD,
            "role": "seller",
            "shop_name": "Locked Shop",
            "pan_number": "123456789",
        },
    )
    assert registration.status_code == 202
    wrong_code = "000000" if delivered[0] != "000000" else "000001"

    for _ in range(5):
        rejected = client.post(
            "/api/v1/auth/email/verify",
            json={"email": "locked@example.com", "code": wrong_code},
        )
        assert rejected.status_code == 400
    locked = client.post(
        "/api/v1/auth/email/verify",
        json={"email": "locked@example.com", "code": delivered[0]},
    )
    assert locked.status_code == 400


def test_buyer_seller_switch_requires_verification_and_downgrade_is_immediate(
    client: TestClient,
    monkeypatch,
) -> None:
    delivered: list[str] = []

    async def capture_email(_email: str, code: str, _settings: Settings) -> None:
        delivered.append(code)

    monkeypatch.setattr(
        "app.services.account_service.send_seller_verification_email",
        capture_email,
    )
    buyer_token = authenticate(client, "9812345687", "buyer")
    headers = {"Authorization": f"Bearer {buyer_token}"}
    pending = client.post(
        "/api/v1/auth/me/switch-role",
        headers=headers,
        json={
            "role": "seller",
            "email": "upgrade@example.com",
            "shop_name": "Farm Store",
            "pan_number": "987654321",
        },
    )
    assert pending.status_code == 202
    assert client.get("/api/v1/auth/me", headers=headers).json()["role"] == "buyer"
    assert client.get("/api/v1/seller/analytics", headers=headers).status_code == 403

    verified = client.post(
        "/api/v1/auth/email/verify",
        json={"email": "upgrade@example.com", "code": delivered[0]},
    )
    assert verified.status_code == 200
    seller_headers = {
        "Authorization": f"Bearer {verified.json()['access_token']}",
    }
    assert client.get("/api/v1/seller/analytics", headers=seller_headers).status_code == 200

    downgraded = client.post(
        "/api/v1/auth/me/switch-role",
        headers=seller_headers,
        json={"role": "buyer"},
    )
    assert downgraded.status_code == 200
    buyer_headers = {
        "Authorization": f"Bearer {downgraded.json()['access_token']}",
    }
    assert downgraded.json()["user"]["role"] == "buyer"
    assert client.get("/api/v1/seller/analytics", headers=buyer_headers).status_code == 403


def test_otp_creates_persistent_jwt_and_protects_seller_routes(client: TestClient) -> None:
    token = authenticate(client, "9812345678", "buyer")

    current = client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert current.status_code == 200
    assert current.json()["role"] == "buyer"
    assert current.json()["phone"] == "+9779812345678"

    dashboard = client.get(
        "/api/v1/seller/analytics",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert dashboard.status_code == 403


def test_invalid_otp_does_not_create_account(client: TestClient) -> None:
    requested = client.post(
        "/api/v1/auth/otp/request",
        json={"phone": "9812345679"},
    )
    assert requested.status_code == 202

    invalid = client.post(
        "/api/v1/auth/otp/verify",
        json={"phone": "9812345679", "code": "000000", "role": "buyer"},
    )
    assert invalid.status_code == 401
    assert client.get("/api/v1/auth/me").status_code == 401


def test_otp_cannot_create_an_unverified_seller(client: TestClient) -> None:
    client.post("/api/v1/auth/otp/request", json={"phone": "9812345688"})
    verified = client.post(
        "/api/v1/auth/otp/verify",
        json={"phone": "9812345688", "code": "246810", "role": "seller"},
    )

    assert verified.status_code == 200
    assert verified.json()["user"]["role"] == "buyer"
    response = client.get(
        "/api/v1/seller/analytics",
        headers={"Authorization": f"Bearer {verified.json()['access_token']}"},
    )
    assert response.status_code == 403


def test_refresh_tokens_rotate_and_reject_reuse(client: TestClient) -> None:
    client.post("/api/v1/auth/otp/request", json={"phone": "9812345682"})
    verified = client.post(
        "/api/v1/auth/otp/verify",
        json={"phone": "9812345682", "code": "246810", "role": "buyer"},
    )
    assert verified.status_code == 200
    initial_refresh = verified.json()["refresh_token"]

    refreshed = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": initial_refresh},
    )
    assert refreshed.status_code == 200
    assert refreshed.json()["refresh_token"] != initial_refresh

    reused = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": initial_refresh},
    )
    assert reused.status_code == 401


def test_logout_revokes_refresh_token(client: TestClient) -> None:
    client.post("/api/v1/auth/otp/request", json={"phone": "9812345683"})
    verified = client.post(
        "/api/v1/auth/otp/verify",
        json={"phone": "9812345683", "code": "246810", "role": "buyer"},
    )
    refresh_token = verified.json()["refresh_token"]

    assert client.post(
        "/api/v1/auth/logout",
        json={"refresh_token": refresh_token},
    ).status_code == 200
    assert client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {verified.json()['access_token']}"},
    ).status_code == 401
    revoked = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": refresh_token},
    )
    assert revoked.status_code == 401


def test_esewa_signature_is_generated_from_server_secret() -> None:
    settings = Settings(
        app_env="test",
        secret_key=SecretStr("test-secret-key-is-at-least-thirty-two"),
        esewa_secret_key=SecretStr("sandbox-signing-secret"),
        public_api_base_url="https://api.example.test",
    )
    order = Order(id="order-1", total_npr=160.0, esewa_ref="txn-1")

    fields = esewa_checkout_fields(order, settings)

    assert fields["signed_field_names"] == "total_amount,transaction_uuid,product_code"
    assert fields["success_url"] == "https://api.example.test/api/v1/payments/esewa/return"
    assert fields["product_code"] == "EPAYTEST"
    message = (
        "total_amount=160.00,transaction_uuid=txn-1,product_code=EPAYTEST"
    )
    expected_signature = base64.b64encode(
        hmac.new(
            b"sandbox-signing-secret",
            message.encode(),
            hashlib.sha256,
        ).digest()
    ).decode()
    assert fields["signature"] == expected_signature


def test_esewa_return_signature_is_checked_before_accepting_success() -> None:
    settings = Settings(
        app_env="test",
        secret_key=SecretStr("test-secret-key-is-at-least-thirty-two"),
        esewa_secret_key=SecretStr("sandbox-signing-secret"),
    )
    payload = {
        "transaction_code": "TEST123",
        "status": "COMPLETE",
        "total_amount": "160.00",
        "transaction_uuid": "txn-1",
        "product_code": "EPAYTEST",
        "signed_field_names": (
            "transaction_code,status,total_amount,transaction_uuid,"
            "product_code,signed_field_names"
        ),
    }
    message = ",".join(
        f"{field}={payload[field]}"
        for field in payload["signed_field_names"].split(",")
    )
    payload["signature"] = base64.b64encode(
        hmac.new(
            b"sandbox-signing-secret",
            message.encode(),
            hashlib.sha256,
        ).digest()
    ).decode()
    encoded = base64.b64encode(json.dumps(payload).encode()).decode()

    assert decode_esewa_return(encoded, settings)["transaction_uuid"] == "txn-1"
    payload["total_amount"] = "1.00"
    tampered = base64.b64encode(json.dumps(payload).encode()).decode()
    with pytest.raises(ValueError, match="signature is invalid"):
        decode_esewa_return(tampered, settings)


def test_reviews_require_a_paid_purchase_and_reject_duplicates(
    client: TestClient,
) -> None:
    seller_token = authenticate(client, "9812345684", "seller")
    product_response = client.post(
        "/api/v1/products",
        headers={"Authorization": f"Bearer {seller_token}"},
        data={
            "name": "Review Test Tomato",
            "category": "vegetables",
            "stock_quantity": "10",
            "stock_unit": "kg",
            "price_npr": "80",
        },
        files=[
            ("images", ("one.jpg", b"first-test-image", "image/jpeg")),
            ("images", ("two.jpg", b"second-test-image", "image/jpeg")),
        ],
    )
    assert product_response.status_code == 201
    product = product_response.json()

    buyer_token = authenticate(client, "9812345685", "buyer")
    order_response = client.post(
        "/api/v1/orders",
        headers={"Authorization": f"Bearer {buyer_token}"},
        json={
            "product_id": product["id"],
            "quantity": 1,
            "buyer_name": "Review Buyer",
            "buyer_phone": "9812345685",
            "buyer_address": "Kathmandu",
        },
    )
    assert order_response.status_code == 201
    review_payload = {
        "seller_id": product["seller_id"],
        "product_id": product["id"],
        "rating": 5,
        "comment": "Fresh produce",
    }
    headers = {"Authorization": f"Bearer {buyer_token}"}
    unpaid_review = client.post(
        "/api/v1/reviews",
        headers=headers,
        json=review_payload,
    )
    assert unpaid_review.status_code == 403

    db_generator = app.dependency_overrides[get_db]()
    db = next(db_generator)
    try:
        order = db.scalar(select(Order).where(Order.id == order_response.json()["id"]))
        assert order is not None
        order.payment_status = "paid"
        db.commit()
    finally:
        db_generator.close()

    paid_review = client.post(
        "/api/v1/reviews",
        headers=headers,
        json=review_payload,
    )
    assert paid_review.status_code == 201
    duplicate_review = client.post(
        "/api/v1/reviews",
        headers=headers,
        json=review_payload,
    )
    assert duplicate_review.status_code == 422


def test_esewa_unavailable_status_response_is_reported_as_gateway_error(
    client: TestClient,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    seller_token = authenticate(client, "9812345686", "seller")
    product_response = client.post(
        "/api/v1/products",
        headers={"Authorization": f"Bearer {seller_token}"},
        data={
            "name": "Payment Test Tomato",
            "category": "vegetables",
            "stock_quantity": "10",
            "stock_unit": "kg",
            "price_npr": "80",
        },
        files=[
            ("images", ("one.jpg", b"first-test-image", "image/jpeg")),
            ("images", ("two.jpg", b"second-test-image", "image/jpeg")),
        ],
    )
    assert product_response.status_code == 201
    buyer_token = authenticate(client, "9812345687", "buyer")
    order_response = client.post(
        "/api/v1/orders",
        headers={"Authorization": f"Bearer {buyer_token}"},
        json={
            "product_id": product_response.json()["id"],
            "quantity": 1,
            "buyer_name": "Payment Buyer",
            "buyer_phone": "9812345687",
            "buyer_address": "Kathmandu",
        },
    )
    assert order_response.status_code == 201
    payment_response = client.post(
        "/api/v1/payments/esewa/initiate",
        headers={"Authorization": f"Bearer {buyer_token}"},
        json={"order_id": order_response.json()["id"]},
    )
    assert payment_response.status_code == 200

    class UnavailableStatusClient:
        def __init__(self, timeout):
            self.timeout = timeout

        async def __aenter__(self):
            return self

        async def __aexit__(self, exc_type, exc_value, traceback):
            return None

        async def get(self, *args, **kwargs):
            return httpx.Response(
                200,
                json={
                    "code": 0,
                    "error_message": "Service is currently unavailable",
                },
            )

    monkeypatch.setattr(httpx, "AsyncClient", UnavailableStatusClient)
    response = client.post(
        "/api/v1/payments/esewa/verify",
        headers={"Authorization": f"Bearer {buyer_token}"},
        json={"transaction_uuid": payment_response.json()["transaction_uuid"]},
    )
    assert response.status_code == 502
    assert response.json()["detail"] == "eSewa payment status service is unavailable"


def test_news_feed_parser_supports_rss_entries() -> None:
    parsed = parse_feed(
        b"""<rss><channel><item>
          <title>New crop forecast</title>
          <link>https://news.example/article</link>
          <description><![CDATA[<p>Farming update &amp; advice</p>]]></description>
          <pubDate>Sat, 21 Nov 2026 10:00:00 +0000</pubDate>
        </item></channel></rss>""",
        "Example News",
    )

    assert parsed == [
        {
            "title": "New crop forecast",
            "link": "https://news.example/article",
            "summary": "Farming update & advice",
            "published_at": "2026-11-21T10:00:00+00:00",
            "source": "Example News",
        }
    ]


def test_news_endpoint_returns_api_items(client: TestClient, monkeypatch) -> None:
    async def fake_news(limit: int) -> list[dict[str, object]]:
        return [
            {
                "title": "Farming update",
                "link": "https://news.example/article",
                "summary": "Crop advice",
                "published_at": None,
                "source": "Example News",
            }
        ][:limit]

    monkeypatch.setattr("app.api.routes.news.fetch_agriculture_news", fake_news)

    response = client.get("/api/v1/news?limit=1")

    assert response.status_code == 200
    assert response.json()[0]["title"] == "Farming update"


def test_seller_can_publish_listing_and_buyer_can_create_pending_order(
    client: TestClient,
) -> None:
    seller_token = authenticate(client, "9812345680", "seller")
    response = client.post(
        "/api/v1/products",
        headers={"Authorization": f"Bearer {seller_token}"},
        data={
            "name": "Tomato",
            "name_ne": "गोलभेडा",
            "category": "vegetables",
            "stock_quantity": "10",
            "stock_unit": "kg",
            "price_npr": "80",
        },
        files=[
            ("images", ("one.jpg", b"first-image", "image/jpeg")),
            ("images", ("two.jpg", b"second-image", "image/jpeg")),
        ],
    )
    assert response.status_code == 201
    product = response.json()
    assert product["seller_id"]
    assert len(product["image_paths"]) == 2

    buyer_token = authenticate(client, "9812345681", "buyer")
    order = client.post(
        "/api/v1/orders",
        headers={"Authorization": f"Bearer {buyer_token}"},
        json={
            "product_id": product["id"],
            "quantity": 2,
            "buyer_name": "Buyer",
            "buyer_phone": "9812345681",
            "buyer_address": "Kathmandu",
        },
    )
    assert order.status_code == 201
    assert order.json()["total_npr"] == 160
    assert order.json()["payment_status"] == "pending"
    refreshed_product = client.get(f"/api/v1/products/{product['id']}")
    assert refreshed_product.json()["stock_quantity"] == 8

    payment = client.post(
        "/api/v1/payments/esewa/initiate",
        headers={"Authorization": f"Bearer {buyer_token}"},
        json={"order_id": order.json()["id"]},
    )
    assert payment.status_code == 200
    payment_data = payment.json()
    checkout_url = urlparse(payment_data["checkout_url"])
    assert checkout_url.netloc == "testserver"
    checkout_path = checkout_url.path
    checkout = client.get(checkout_path)
    assert checkout.status_code == 200
    assert b"EPAYTEST" in checkout.content
    assert b"http://testserver/api/v1/payments/esewa/return" in checkout.content
    assert payment_data["form_url"].startswith("https://rc-epay.esewa.com.np/")
    assert payment_data["form_fields"]["product_code"] == "EPAYTEST"
    assert (
        payment_data["form_fields"]["transaction_uuid"]
        == payment_data["transaction_uuid"]
    )

    updated = client.patch(
        f"/api/v1/products/{product['id']}",
        headers={"Authorization": f"Bearer {seller_token}"},
        json={
            "name": "Fresh Tomato",
            "name_ne": "ताजा गोलभेडा",
            "category": "vegetables",
            "stock_quantity": 12,
            "stock_unit": "kg",
            "price_npr": 95,
        },
    )
    assert updated.status_code == 200
    assert updated.json()["name"] == "Fresh Tomato"
    assert updated.json()["stock_quantity"] == 12
    assert updated.json()["price_npr"] == 95
    assert updated.json()["image_paths"] == product["image_paths"]

    other_seller_token = authenticate(client, "9812345682", "seller")
    not_owner = client.patch(
        f"/api/v1/products/{product['id']}",
        headers={"Authorization": f"Bearer {other_seller_token}"},
        json={
            "name": "Changed",
            "name_ne": None,
            "category": "vegetables",
            "stock_quantity": 1,
            "stock_unit": "kg",
            "price_npr": 1,
        },
    )
    assert not_owner.status_code == 404

    buyer_edit = client.patch(
        f"/api/v1/products/{product['id']}",
        headers={"Authorization": f"Bearer {buyer_token}"},
        json={
            "name": "Changed",
            "name_ne": None,
            "category": "vegetables",
            "stock_quantity": 1,
            "stock_unit": "kg",
            "price_npr": 1,
        },
    )
    assert buyer_edit.status_code == 403


def test_product_search_combines_name_shop_category_and_price_filters(
    client: TestClient,
) -> None:
    seller_token = authenticate(client, "9812345689", "seller")
    response = client.post(
        "/api/v1/products",
        headers={"Authorization": f"Bearer {seller_token}"},
        data={
            "name": "Fresh Tomato",
            "category": "vegetables",
            "stock_quantity": "10",
            "stock_unit": "kg",
            "price_npr": "80",
        },
        files=[
            ("images", ("one.jpg", b"first-image", "image/jpeg")),
            ("images", ("two.jpg", b"second-image", "image/jpeg")),
        ],
    )
    assert response.status_code == 201
    assert response.json()["seller_name"] == "Test Shop"

    product_name_search = client.get(
        "/api/v1/products",
        params={
            "search": "tOm",
            "category": "vegetables",
            "min_price": 70,
            "max_price": 90,
        },
    )
    shop_search = client.get(
        "/api/v1/products",
        params={"search": "test sh", "min_price": 80},
    )
    no_match = client.get(
        "/api/v1/products",
        params={"search": "unlisted crop"},
    )

    assert product_name_search.status_code == 200
    assert [item["id"] for item in product_name_search.json()] == [
        response.json()["id"]
    ]
    assert [item["id"] for item in shop_search.json()] == [response.json()["id"]]
    assert no_match.json() == []
    assert client.get(
        "/api/v1/products",
        params={"min_price": 100, "max_price": 10},
    ).status_code == 422
