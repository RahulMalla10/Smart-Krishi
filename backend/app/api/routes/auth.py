from fastapi import APIRouter, Depends, HTTPException, Response, status
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user
from app.core.config import Settings, get_settings
from app.database.session import get_db
from app.models.user import User
from app.schemas.auth import (
    EmailVerificationRequest,
    LoginRequest,
    OtpRequested,
    OtpRequest,
    OtpVerify,
    RegisterRequest,
    RefreshRequest,
    ResendVerificationRequest,
    RoleSwitchRequest,
    RoleUpdate,
    TokenResponse,
    UserSummary,
    VerificationPending,
)
from app.services.account_service import (
    AccountConflictError,
    InvalidCredentialsError,
    login_account,
    register_account,
    resend_seller_verification,
    switch_role,
    verify_seller_email,
)
from app.services.auth_service import (
    request_otp,
    revoke_refresh_token,
    rotate_refresh_token,
    verify_otp,
)

router = APIRouter(prefix="/auth", tags=["authentication"])


def _user_summary(user: User) -> UserSummary:
    role = user.role if user.role != "seller" or user.email_verified else "buyer"
    return UserSummary(
        id=user.id,
        phone=user.phone,
        email=user.email,
        full_name=user.full_name,
        role=role,
        email_verified=user.email_verified,
        shop_name=user.shop_name,
    )


def _token_response(
    user: User,
    access_token: str,
    refresh_token: str,
    settings: Settings,
) -> TokenResponse:
    return TokenResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        expires_in=settings.jwt_access_token_expire_minutes * 60,
        user=_user_summary(user),
    )


@router.post(
    "/register",
    response_model=TokenResponse | VerificationPending,
)
async def register(
    payload: RegisterRequest,
    response: Response,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> TokenResponse | VerificationPending:
    try:
        user, access_token, refresh_token, verification_pending = await register_account(
            db,
            payload,
            settings,
        )
    except AccountConflictError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    if verification_pending:
        response.status_code = status.HTTP_202_ACCEPTED
        return VerificationPending(
            detail="If the account can be created, a verification email has been sent."
        )
    if user is None or access_token is None or refresh_token is None:
        raise HTTPException(status_code=500, detail="Unable to complete registration")
    return _token_response(user, access_token, refresh_token, settings)


@router.post("/login", response_model=TokenResponse)
def login(
    payload: LoginRequest,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> TokenResponse:
    try:
        user, access_token, refresh_token = login_account(
            db,
            str(payload.email),
            payload.password,
            settings,
        )
    except InvalidCredentialsError as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc
    return _token_response(user, access_token, refresh_token, settings)


@router.post("/email/verify", response_model=TokenResponse)
async def verify_seller_email_code(
    payload: EmailVerificationRequest,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> TokenResponse:
    try:
        user, access_token, refresh_token = await verify_seller_email(
            db,
            str(payload.email),
            payload.code,
            settings,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return _token_response(user, access_token, refresh_token, settings)


@router.post(
    "/email/resend",
    response_model=OtpRequested,
    status_code=status.HTTP_202_ACCEPTED,
)
async def resend_seller_email(
    payload: ResendVerificationRequest,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> OtpRequested:
    try:
        await resend_seller_verification(db, str(payload.email), settings)
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    return OtpRequested(
        detail="If a verification is pending, a new code will be sent when eligible."
    )


@router.post("/otp/request", response_model=OtpRequested, status_code=status.HTTP_202_ACCEPTED)
async def send_otp(
    payload: OtpRequest,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> OtpRequested:
    try:
        await request_otp(db, payload.phone, settings)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except TimeoutError as exc:
        raise HTTPException(status_code=429, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc
    return OtpRequested(detail="If the number is eligible, a verification code has been sent.")


@router.post("/otp/verify", response_model=TokenResponse)
async def verify_code(
    payload: OtpVerify,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> TokenResponse:
    try:
        user, access_token, refresh_token = await verify_otp(
            db,
            payload.phone,
            payload.code,
            payload.role,
            settings,
        )
    except ValueError as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc
    return _token_response(user, access_token, refresh_token, settings)


@router.post("/refresh", response_model=TokenResponse)
def refresh_session(
    payload: RefreshRequest,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> TokenResponse:
    try:
        user, access_token, refresh_token = rotate_refresh_token(
            db,
            payload.refresh_token,
            settings,
        )
    except ValueError as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc
    return _token_response(user, access_token, refresh_token, settings)


@router.post("/logout")
def logout(
    payload: RefreshRequest,
    db: Session = Depends(get_db),
) -> dict[str, str]:
    revoke_refresh_token(db, payload.refresh_token)
    return {"detail": "Signed out"}


@router.get("/me", response_model=UserSummary)
def current_account(user: User = Depends(get_current_user)) -> UserSummary:
    return _user_summary(user)


@router.post(
    "/me/switch-role",
    response_model=TokenResponse | VerificationPending,
)
async def change_role(
    payload: RoleSwitchRequest,
    response: Response,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
    settings: Settings = Depends(get_settings),
) -> TokenResponse | VerificationPending:
    try:
        updated, access_token, refresh_token, verification_pending = await switch_role(
            db,
            user,
            role=payload.role,
            email=str(payload.email) if payload.email is not None else None,
            shop_name=payload.shop_name,
            pan_number=payload.pan_number,
            settings=settings,
        )
    except AccountConflictError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    if verification_pending:
        response.status_code = status.HTTP_202_ACCEPTED
        return VerificationPending(
            detail="Verify your email to activate seller privileges."
        )
    if updated is None or access_token is None or refresh_token is None:
        raise HTTPException(status_code=500, detail="Unable to switch account role")
    return _token_response(updated, access_token, refresh_token, settings)


@router.patch("/me/role", response_model=UserSummary)
def update_role(
    payload: RoleUpdate,
    db: Session = Depends(get_db),
    user: User = Depends(get_current_user),
) -> UserSummary:
    if payload.role == "seller" and not (
        user.email_verified and user.shop_name and user.pan_number
    ):
        raise HTTPException(
            status_code=403,
            detail="Complete seller verification before switching to seller",
        )
    user.role = payload.role
    db.commit()
    db.refresh(user)
    return _user_summary(user)


