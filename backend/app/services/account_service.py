import hashlib
import hmac
import json
import logging
import secrets
from datetime import datetime, timedelta, timezone

from pwdlib import PasswordHash
from sqlalchemy import func, select, update
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.models.user import SellerEmailVerification, User
from app.schemas.auth import RegisterRequest
from app.services.auth_service import issue_token_pair
from app.services.email_service import send_seller_verification_email

logger = logging.getLogger(__name__)
PASSWORD_HASHER = PasswordHash.recommended()
DUMMY_PASSWORD_HASH = PASSWORD_HASHER.hash(secrets.token_urlsafe(32))
SELLER_VERIFICATION_TTL = timedelta(days=1)
VERIFICATION_RESEND_COOLDOWN = timedelta(seconds=60)
VERIFICATION_DAILY_LIMIT = 3
VERIFICATION_MAX_ATTEMPTS = 5


class AccountConflictError(ValueError):
    pass


class InvalidCredentialsError(ValueError):
    pass


def _verification_code_hash(email: str, code: str, settings: Settings) -> str:
    key = settings.secret_key.get_secret_value().encode()
    value = f"{_normalized_email(email)}:{code}".encode()
    return hmac.new(key, value, hashlib.sha256).hexdigest()


def _aware(value: datetime) -> datetime:
    return value.replace(tzinfo=timezone.utc) if value.tzinfo is None else value


def _normalized_email(email: str) -> str:
    return email.strip().lower()


async def register_account(
    db: Session,
    payload: RegisterRequest,
    settings: Settings,
) -> tuple[User | None, str | None, str | None, bool]:
    email = _normalized_email(str(payload.email))
    from app.services.auth_service import normalize_phone

    phone = normalize_phone(payload.phone)
    existing_email = db.scalar(select(User).where(User.email == email))
    existing_phone = db.scalar(select(User).where(User.phone == phone))

    if payload.role == "buyer":
        if existing_email is not None or (
            existing_phone is not None
            and (existing_phone.email is not None or existing_phone.password_hash is not None)
        ):
            raise AccountConflictError("Unable to register with the provided details")
        if existing_email is not None and existing_email is not existing_phone:
            raise AccountConflictError("Unable to register with the provided details")
        user = existing_phone or User(phone=phone)
        user.email = email
        user.full_name = payload.full_name
        user.password_hash = PASSWORD_HASHER.hash(payload.password)
        user.role = "buyer"
        user.email_verified = False
        db.add(user)
        db.commit()
        db.refresh(user)
        access_token, refresh_token = issue_token_pair(db, user, settings)
        return user, access_token, refresh_token, False

    if existing_email is not None:
        return None, None, None, True
    if existing_phone is not None and (
        existing_phone.email is not None or existing_phone.password_hash is not None
    ):
        return None, None, None, True

    registration_data = {
        "phone": phone,
        "full_name": payload.full_name,
        "password_hash": PASSWORD_HASHER.hash(payload.password),
        "shop_name": payload.shop_name,
        "pan_number": payload.pan_number,
    }
    await _issue_verification(
        db,
        email=email,
        purpose="seller_registration",
        user_id=existing_phone.id if existing_phone else None,
        registration_data=registration_data,
        settings=settings,
    )
    return None, None, None, True


def login_account(
    db: Session,
    email: str,
    password: str,
    settings: Settings,
) -> tuple[User, str, str]:
    normalized = _normalized_email(email)
    user = db.scalar(select(User).where(User.email == normalized))
    stored_hash = user.password_hash if user is not None else DUMMY_PASSWORD_HASH
    valid = PASSWORD_HASHER.verify(password, stored_hash)
    if user is None or user.password_hash is None or not valid:
        raise InvalidCredentialsError("Email or password is incorrect")
    access_token, refresh_token = issue_token_pair(db, user, settings)
    return user, access_token, refresh_token


async def switch_role(
    db: Session,
    user: User,
    *,
    role: str,
    email: str | None,
    shop_name: str | None,
    pan_number: str | None,
    settings: Settings,
) -> tuple[User | None, str | None, str | None, bool]:
    if role == "buyer":
        user.role = "buyer"
        db.commit()
        db.refresh(user)
        access_token, refresh_token = issue_token_pair(db, user, settings)
        return user, access_token, refresh_token, False

    target_email = _normalized_email(email or user.email or "")
    if not target_email:
        raise ValueError("An email address is required for seller verification")
    existing_email = db.scalar(select(User).where(User.email == target_email))
    if existing_email is not None and existing_email.id != user.id:
        raise AccountConflictError("Unable to use the provided account details")

    if user.email_verified and user.email == target_email:
        user.role = "seller"
        user.shop_name = shop_name
        user.pan_number = pan_number
        db.commit()
        db.refresh(user)
        access_token, refresh_token = issue_token_pair(db, user, settings)
        return user, access_token, refresh_token, False

    await _issue_verification(
        db,
        email=target_email,
        purpose="seller_upgrade",
        user_id=user.id,
        registration_data={"shop_name": shop_name, "pan_number": pan_number},
        settings=settings,
    )
    return None, None, None, True


async def verify_seller_email(
    db: Session,
    email: str,
    code: str,
    settings: Settings,
) -> tuple[User, str, str]:
    normalized = _normalized_email(email)
    verification = db.scalar(
        select(SellerEmailVerification)
        .where(
            SellerEmailVerification.email == normalized,
            SellerEmailVerification.used_at.is_(None),
        )
        .order_by(SellerEmailVerification.created_at.desc())
        .limit(1)
        .with_for_update()
    )
    now = datetime.now(timezone.utc)
    if (
        verification is None
        or _aware(verification.expires_at) <= now
        or verification.attempts >= VERIFICATION_MAX_ATTEMPTS
    ):
        raise ValueError("Verification code is invalid or expired")

    provided_hash = _verification_code_hash(normalized, code, settings)
    if not hmac.compare_digest(verification.code_hash, provided_hash):
        verification.attempts += 1
        db.commit()
        raise ValueError("Verification code is invalid or expired")

    claimed = db.execute(
        update(SellerEmailVerification)
        .where(
            SellerEmailVerification.code_hash == verification.code_hash,
            SellerEmailVerification.used_at.is_(None),
            SellerEmailVerification.expires_at > now,
            SellerEmailVerification.attempts < VERIFICATION_MAX_ATTEMPTS,
        )
        .values(used_at=now)
        .execution_options(synchronize_session=False)
    )
    if claimed.rowcount != 1:
        raise ValueError("Verification code is invalid or expired")

    data = json.loads(verification.registration_data or "{}")
    email_owner = db.scalar(select(User).where(User.email == verification.email))
    if verification.purpose == "seller_registration":
        user = db.get(User, verification.user_id) if verification.user_id else None
        if email_owner is not None and (user is None or email_owner.id != user.id):
            raise ValueError("Verification code is invalid or expired")
        if user is None:
            user = User(phone=data["phone"])
            db.add(user)
        elif user.email is not None or user.password_hash is not None:
            raise ValueError("Verification code is invalid or expired")
        user.email = verification.email
        user.full_name = data["full_name"]
        user.password_hash = data["password_hash"]
        user.shop_name = data["shop_name"]
        user.pan_number = data["pan_number"]
    elif verification.purpose == "seller_upgrade":
        user = db.get(User, verification.user_id)
        if user is None or (email_owner is not None and email_owner.id != user.id):
            raise ValueError("Verification code is invalid or expired")
        user.email = verification.email
        user.shop_name = data["shop_name"]
        user.pan_number = data["pan_number"]
    else:
        raise ValueError("Verification code is invalid or expired")

    user.email_verified = True
    user.role = "seller"
    verification.used_at = now
    verification.registration_data = None
    db.commit()
    db.refresh(user)
    access_token, refresh_token = issue_token_pair(db, user, settings)
    return user, access_token, refresh_token


async def resend_seller_verification(
    db: Session,
    email: str,
    settings: Settings,
) -> None:
    normalized = _normalized_email(email)
    pending = db.scalar(
        select(SellerEmailVerification)
        .where(
            SellerEmailVerification.email == normalized,
            SellerEmailVerification.used_at.is_(None),
        )
        .order_by(SellerEmailVerification.created_at.desc())
        .limit(1)
    )
    if pending is None:
        return
    if datetime.now(timezone.utc) - _aware(pending.created_at) < VERIFICATION_RESEND_COOLDOWN:
        return
    await _issue_verification(
        db,
        email=normalized,
        purpose=pending.purpose,
        user_id=pending.user_id,
        registration_data=json.loads(pending.registration_data or "{}"),
        settings=settings,
    )


async def _issue_verification(
    db: Session,
    *,
    email: str,
    purpose: str,
    user_id: str | None,
    registration_data: dict[str, object],
    settings: Settings,
) -> None:
    now = datetime.now(timezone.utc)
    latest = db.scalar(
        select(SellerEmailVerification)
        .where(
            SellerEmailVerification.email == email,
            SellerEmailVerification.used_at.is_(None),
        )
        .order_by(SellerEmailVerification.created_at.desc())
        .limit(1)
    )
    if latest is not None and now - _aware(latest.created_at) < VERIFICATION_RESEND_COOLDOWN:
        return

    recent_count = db.scalar(
        select(func.count())
        .select_from(SellerEmailVerification)
        .where(
            SellerEmailVerification.email == email,
            SellerEmailVerification.created_at >= now - timedelta(days=1),
        )
    )
    if recent_count is not None and recent_count >= VERIFICATION_DAILY_LIMIT:
        return

    db.execute(
        update(SellerEmailVerification)
        .where(
            SellerEmailVerification.email == email,
            SellerEmailVerification.used_at.is_(None),
        )
        .values(used_at=now, registration_data=None)
    )
    code = f"{secrets.randbelow(1_000_000):06d}"
    challenge = SellerEmailVerification(
        code_hash=_verification_code_hash(email, code, settings),
        email=email,
        purpose=purpose,
        user_id=user_id,
        registration_data=json.dumps(registration_data),
        expires_at=now + SELLER_VERIFICATION_TTL,
    )
    db.add(challenge)
    db.commit()
    try:
        await send_seller_verification_email(email, code, settings)
    except RuntimeError:
        challenge.used_at = datetime.now(timezone.utc)
        challenge.registration_data = None
        db.commit()
        logger.exception("Seller verification email delivery failed")
        raise
