from collections.abc import Callable
from datetime import datetime, timezone

from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.database.session import get_db
from app.models.user import RefreshSession, User
from app.services.auth_service import decode_access_token

bearer_scheme = HTTPBearer(auto_error=False)


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> User:
    if credentials is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required",
            headers={"WWW-Authenticate": "Bearer"},
        )
    try:
        payload = decode_access_token(credentials.credentials, settings)
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(exc),
            headers={"WWW-Authenticate": "Bearer"},
        ) from exc
    session_id = payload.get("sid")
    if not isinstance(session_id, str):
        raise HTTPException(status_code=401, detail="Session is no longer active")
    session = db.get(RefreshSession, session_id)
    if session is None or session.revoked_at is not None:
        raise HTTPException(status_code=401, detail="Session is no longer active")
    expires_at = (
        session.expires_at.replace(tzinfo=timezone.utc)
        if session.expires_at.tzinfo is None
        else session.expires_at
    )
    if expires_at <= datetime.now(timezone.utc):
        raise HTTPException(status_code=401, detail="Session has expired")
    user_id = payload.get("sub")
    user = db.scalar(select(User).where(User.id == user_id))
    if user is None:
        raise HTTPException(status_code=401, detail="Account no longer exists")
    return user


def require_roles(*roles: str) -> Callable[..., User]:
    def role_guard(user: User = Depends(get_current_user)) -> User:
        if user.role not in roles or (
            "seller" in roles and user.role == "seller" and not user.email_verified
        ):
            raise HTTPException(status_code=403, detail="Insufficient role")
        return user

    return role_guard
