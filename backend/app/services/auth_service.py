import hashlib
import hmac
import logging
import secrets
from datetime import datetime, timedelta, timezone
from urllib.parse import quote

import httpx
from jose import JWTError, jwt
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.models.user import OtpChallenge, RefreshSession, User

logger = logging.getLogger(__name__)
JWT_ALGORITHM = "HS256"
OTP_TTL = timedelta(minutes=5)
OTP_MAX_ATTEMPTS = 5


def normalize_phone(phone: str) -> str:
    digits = "".join(char for char in phone if char.isdigit())
    if len(digits) < 8 or len(digits) > 15:
        raise ValueError("Enter a valid phone number")
    if digits.startswith("977"):
        normalized = f"+{digits}"
    elif len(digits) == 10:
        normalized = f"+977{digits}"
    else:
        normalized = f"+{digits}"
    return normalized


def _otp_hash(phone: str, code: str, secret: str) -> str:
    message = f"{phone}:{code}".encode()
    return hmac.new(secret.encode(), message, hashlib.sha256).hexdigest()


async def request_otp(db: Session, phone: str, settings: Settings) -> None:
    normalized = normalize_phone(phone)
    now = datetime.now(timezone.utc)
    latest = db.scalar(
        select(OtpChallenge)
        .where(OtpChallenge.phone == normalized)
        .order_by(OtpChallenge.created_at.desc())
        .limit(1)
    )
    if latest is not None:
        expiry = (
            latest.expires_at.replace(tzinfo=timezone.utc)
            if latest.expires_at.tzinfo is None
            else latest.expires_at
        )
        if expiry > now + OTP_TTL - timedelta(seconds=30):
            raise TimeoutError("Wait before requesting another verification code")
    db.execute(delete(OtpChallenge).where(OtpChallenge.phone == normalized))

    if settings.otp_provider == "twilio":
        url = (
            "https://verify.twilio.com/v2/Services/"
            f"{quote(settings.twilio_verify_service_sid, safe='')}/Verifications"
        )
        try:
            async with httpx.AsyncClient(timeout=10) as client:
                response = await client.post(
                    url,
                    data={"To": normalized, "Channel": "sms"},
                    auth=(
                        settings.twilio_account_sid,
                        settings.twilio_auth_token.get_secret_value(),
                    ),
                )
        except httpx.HTTPError as exc:
            raise RuntimeError("Unable to reach the SMS provider") from exc
        if response.status_code >= 400:
            logger.error("Twilio Verify request failed with status %s", response.status_code)
            raise RuntimeError("Unable to send verification code")
        challenge = OtpChallenge(
            phone=normalized,
            code_hash="twilio",
            expires_at=now + OTP_TTL,
        )
    else:
        code = settings.otp_dev_code or f"{secrets.randbelow(1_000_000):06d}"
        logger.warning("Development OTP for %s: %s", normalized, code)
        challenge = OtpChallenge(
            phone=normalized,
            code_hash=_otp_hash(normalized, code, settings.secret_key.get_secret_value()),
            expires_at=now + OTP_TTL,
        )

    db.add(challenge)
    db.commit()


async def verify_otp(
    db: Session,
    phone: str,
    code: str,
    _requested_role: str,
    settings: Settings,
) -> tuple[User, str, str]:
    normalized = normalize_phone(phone)
    challenge = db.scalar(
        select(OtpChallenge)
        .where(
            OtpChallenge.phone == normalized,
            OtpChallenge.consumed_at.is_(None),
        )
        .order_by(OtpChallenge.created_at.desc())
        .limit(1)
    )
    now = datetime.now(timezone.utc)
    expiry = challenge.expires_at.replace(tzinfo=timezone.utc) if challenge and challenge.expires_at.tzinfo is None else challenge.expires_at if challenge else now
    if challenge is None or expiry <= now or challenge.attempts >= OTP_MAX_ATTEMPTS:
        raise ValueError("Verification code expired or unavailable")

    valid = False
    if settings.otp_provider == "twilio":
        url = (
            "https://verify.twilio.com/v2/Services/"
            f"{quote(settings.twilio_verify_service_sid, safe='')}/VerificationCheck"
        )
        try:
            async with httpx.AsyncClient(timeout=10) as client:
                response = await client.post(
                    url,
                    data={"To": normalized, "Code": code},
                    auth=(
                        settings.twilio_account_sid,
                        settings.twilio_auth_token.get_secret_value(),
                    ),
                )
        except httpx.HTTPError as exc:
            raise RuntimeError("Unable to reach the SMS provider") from exc
        if response.status_code >= 400:
            logger.error("Twilio Verify check failed with status %s", response.status_code)
            raise RuntimeError("Unable to verify code")
        valid = response.json().get("status") == "approved"
    else:
        actual = _otp_hash(normalized, code, settings.secret_key.get_secret_value())
        valid = hmac.compare_digest(challenge.code_hash, actual)

    if not valid:
        challenge.attempts += 1
        db.commit()
        raise ValueError("Invalid verification code")

    challenge.consumed_at = now
    user = db.scalar(select(User).where(User.phone == normalized))
    if user is None:
        user = User(phone=normalized, role="buyer")
        db.add(user)
    db.commit()
    db.refresh(user)
    access_token, refresh_token = issue_token_pair(db, user, settings)
    return user, access_token, refresh_token


def _issue_access_token(user: User, settings: Settings, session_id: str) -> str:
    now = datetime.now(timezone.utc)
    expires_in = settings.jwt_access_token_expire_minutes * 60
    return jwt.encode(
        {
            "sub": user.id,
            "role": user.role,
            "sid": session_id,
            "iat": now,
            "exp": now + timedelta(seconds=expires_in),
        },
        settings.secret_key.get_secret_value(),
        algorithm=JWT_ALGORITHM,
    )


def _refresh_token_hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def _create_refresh_session(db: Session, user: User, settings: Settings) -> tuple[str, str]:
    token = secrets.token_urlsafe(48)
    token_hash = _refresh_token_hash(token)
    db.add(
        RefreshSession(
            token_hash=token_hash,
            user_id=user.id,
            expires_at=datetime.now(timezone.utc)
            + timedelta(days=settings.jwt_refresh_token_expire_days),
        )
    )
    db.commit()
    return token, token_hash


def issue_token_pair(db: Session, user: User, settings: Settings) -> tuple[str, str]:
    refresh_token, session_id = _create_refresh_session(db, user, settings)
    return _issue_access_token(user, settings, session_id), refresh_token


def rotate_refresh_token(
    db: Session,
    token: str,
    settings: Settings,
) -> tuple[User, str, str]:
    session = db.scalar(
        select(RefreshSession)
        .where(RefreshSession.token_hash == _refresh_token_hash(token))
        .with_for_update()
    )
    now = datetime.now(timezone.utc)
    expiry = (
        session.expires_at.replace(tzinfo=timezone.utc)
        if session is not None and session.expires_at.tzinfo is None
        else session.expires_at
        if session is not None
        else now
    )
    if session is None or session.revoked_at is not None or expiry <= now:
        raise ValueError("Refresh token is invalid or expired")
    user = db.get(User, session.user_id)
    if user is None:
        raise ValueError("Account no longer exists")
    session.revoked_at = now
    db.commit()
    access_token, refresh_token = issue_token_pair(db, user, settings)
    return user, access_token, refresh_token


def revoke_refresh_token(db: Session, token: str) -> None:
    session = db.scalar(
        select(RefreshSession).where(
            RefreshSession.token_hash == _refresh_token_hash(token),
            RefreshSession.revoked_at.is_(None),
        )
    )
    if session is not None:
        session.revoked_at = datetime.now(timezone.utc)
        db.commit()


def decode_access_token(token: str, settings: Settings) -> dict[str, object]:
    try:
        return jwt.decode(
            token,
            settings.secret_key.get_secret_value(),
            algorithms=[JWT_ALGORITHM],
        )
    except JWTError as exc:
        raise ValueError("Invalid or expired access token") from exc
