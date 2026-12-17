import html
import logging
import uuid
from typing import Annotated, Literal

from fastapi import (
    APIRouter,
    Depends,
    File,
    Form,
    HTTPException,
    Query,
    Request,
    UploadFile,
    status,
)
from fastapi.responses import HTMLResponse
from jose import JWTError, jwt
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.dependencies import get_current_user, require_roles
from app.core.config import Settings, get_settings
from app.database.session import get_db
from app.models.marketplace import Order, Product
from app.models.user import User
from app.schemas.marketplace import (
    EsewaInitiateRequest,
    EsewaInitiateResponse,
    EsewaVerifyRequest,
    OrderCreate,
    OrderOut,
    ProductOut,
    ProductUpdate,
    ReviewCreate,
    ReviewOut,
)
from app.services.marketplace_service import (
    create_order,
    create_product,
    create_review,
    confirm_esewa_callback,
    decode_esewa_return,
    esewa_checkout_fields,
    initiate_esewa,
    list_products,
    list_reviews,
    serialize_product,
    update_product,
    verify_esewa,
)

logger = logging.getLogger(__name__)
router = APIRouter(tags=["marketplace"])


@router.get("/products", response_model=list[ProductOut])
def products(
    category: Literal["all", "vegetables", "fruits", "dairy"] = Query("all"),
    search: str | None = Query(default=None, max_length=120),
    min_price: float | None = Query(default=None, ge=0),
    max_price: float | None = Query(default=None, ge=0),
    db: Session = Depends(get_db),
) -> list[ProductOut]:
    if min_price is not None and max_price is not None and min_price > max_price:
        raise HTTPException(status_code=422, detail="Minimum price cannot exceed maximum price")
    return [
        ProductOut(**serialize_product(row))
        for row in list_products(db, category, search, min_price, max_price)
    ]


@router.get("/products/{product_id}", response_model=ProductOut)
def product_detail(product_id: str, db: Session = Depends(get_db)) -> ProductOut:
    row = db.get(Product, product_id)
    if row is None:
        raise HTTPException(status_code=404, detail="Product not found")
    return ProductOut(**serialize_product(row))


@router.post("/products", response_model=ProductOut, status_code=status.HTTP_201_CREATED)
async def publish_product(
    name: Annotated[str, Form(min_length=1, max_length=160)],
    category: Annotated[Literal["vegetables", "fruits", "dairy"], Form()],
    stock_quantity: Annotated[float, Form(gt=0)],
    stock_unit: Annotated[str, Form(min_length=1, max_length=16)],
    price_npr: Annotated[float, Form(gt=0)],
    images: Annotated[list[UploadFile], File()],
    name_ne: Annotated[str | None, Form(max_length=160)] = None,
    db: Session = Depends(get_db),
    seller: User = Depends(require_roles("seller")),
    settings: Settings = Depends(get_settings),
) -> ProductOut:
    if len(images) < 2 or len(images) > 5:
        raise HTTPException(status_code=422, detail="Upload between 2 and 5 photos")
    settings.upload_directory.mkdir(parents=True, exist_ok=True)
    saved_paths: list[str] = []
    try:
        for image in images:
            if image.content_type not in {"image/jpeg", "image/png", "image/webp"}:
                raise HTTPException(
                    status_code=415,
                    detail="Only JPEG, PNG, and WebP images are supported",
                )
            content = await image.read(8 * 1024 * 1024 + 1)
            if len(content) > 8 * 1024 * 1024:
                raise HTTPException(status_code=413, detail="Each image must be 8 MB or smaller")
            extension = {"image/jpeg": ".jpg", "image/png": ".png", "image/webp": ".webp"}[
                image.content_type
            ]
            filename = f"{uuid.uuid4()}{extension}"
            path = settings.upload_directory / filename
            path.write_bytes(content)
            saved_paths.append(f"/uploads/{filename}")
    except OSError:
        logger.exception("Could not save product images")
        raise HTTPException(status_code=500, detail="Could not save product images") from None
    finally:
        for image in images:
            await image.close()

    product = create_product(
        db,
        seller,
        name=name,
        name_ne=name_ne,
        category=category,
        image_paths=saved_paths,
        stock_quantity=stock_quantity,
        stock_unit=stock_unit,
        price_npr=price_npr,
    )
    return ProductOut(**serialize_product(product))


@router.patch("/products/{product_id}", response_model=ProductOut)
def edit_product(
    product_id: str,
    payload: ProductUpdate,
    db: Session = Depends(get_db),
    seller: User = Depends(require_roles("seller")),
) -> ProductOut:
    try:
        product = update_product(
            db,
            seller,
            product_id,
            **payload.model_dump(),
        )
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    return ProductOut(**serialize_product(product))


@router.post("/orders", response_model=OrderOut, status_code=status.HTTP_201_CREATED)
def place_order(
    payload: OrderCreate,
    db: Session = Depends(get_db),
    buyer: User = Depends(require_roles("buyer")),
) -> OrderOut:
    try:
        return create_order(db, buyer, payload.model_dump())
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except PermissionError as exc:
        raise HTTPException(status_code=403, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc


@router.post("/payments/esewa/initiate", response_model=EsewaInitiateResponse)
def initiate_payment(
    payload: EsewaInitiateRequest,
    request: Request,
    db: Session = Depends(get_db),
    buyer: User = Depends(require_roles("buyer")),
    settings: Settings = Depends(get_settings),
) -> EsewaInitiateResponse:
    api_base_url = (
        settings.public_api_base_url
        if settings.app_env == "production"
        else str(request.base_url).rstrip("/")
    )
    try:
        order, checkout_url = initiate_esewa(
            db,
            buyer,
            payload.order_id,
            settings,
            api_base_url,
        )
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    return EsewaInitiateResponse(
        checkout_url=checkout_url,
        transaction_uuid=order.esewa_ref or "",
        form_url=settings.esewa_form_url,
        form_fields=esewa_checkout_fields(order, settings, api_base_url),
    )


@router.get(
    "/payments/esewa/checkout/{checkout_token}",
    response_class=HTMLResponse,
    include_in_schema=False,
)
def esewa_checkout(
    checkout_token: str,
    request: Request,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> HTMLResponse:
    try:
        payload = jwt.decode(
            checkout_token,
            settings.secret_key.get_secret_value(),
            algorithms=["HS256"],
        )
    except JWTError as exc:
        raise HTTPException(status_code=401, detail="Checkout link expired or invalid") from exc
    order = db.get(Order, payload.get("order_id"))
    if (
        order is None
        or order.buyer_id != payload.get("sub")
        or order.esewa_ref != payload.get("transaction_uuid")
        or order.payment_status != "pending"
    ):
        raise HTTPException(status_code=404, detail="Pending checkout not found")
    api_base_url = (
        settings.public_api_base_url
        if settings.app_env == "production"
        else str(request.base_url).rstrip("/")
    )
    try:
        fields = esewa_checkout_fields(order, settings, api_base_url)
    except (RuntimeError, ValueError) as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc

    field_markup = "".join(
        f'<input type="hidden" name="{html.escape(name)}" '
        f'value="{html.escape(value)}">'
        for name, value in fields.items()
    )
    form_url = html.escape(settings.esewa_form_url, quote=True)
    page = (
        "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\">"
        "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
        "<title>eSewa</title></head><body>"
        f'<form id="payment" action="{form_url}" method="POST">'
        f"{field_markup}<button type=\"submit\">Continue</button></form>"
        "<script>document.getElementById('payment').submit();</script>"
        "</body></html>"
    )
    return HTMLResponse(page)


@router.get(
    "/payments/esewa/return",
    response_class=HTMLResponse,
    include_in_schema=False,
)
async def esewa_return(
    data: str,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> HTMLResponse:
    try:
        payload = decode_esewa_return(data, settings)
        transaction_uuid = str(payload["transaction_uuid"])
        await confirm_esewa_callback(db, transaction_uuid, settings)
    except (ValueError, KeyError) as exc:
        return HTMLResponse(
            "<!doctype html><html><body><h1>Payment not confirmed</h1>"
            "<p>Return to Smart Krishi and check the transaction status.</p></body></html>",
            status_code=400,
        )
    except LookupError:
        return HTMLResponse(
            "<!doctype html><html><body><h1>Payment not confirmed</h1></body></html>",
            status_code=404,
        )
    except RuntimeError:
        return HTMLResponse(
            "<!doctype html><html><body><h1>Payment status unavailable</h1>"
            "<p>Return to Smart Krishi and try checking again.</p></body></html>",
            status_code=502,
        )
    return HTMLResponse(
        "<!doctype html><html><body><h1>Payment confirmed</h1>"
        "<p>You can return to Smart Krishi.</p></body></html>"
    )


@router.get(
    "/payments/esewa/failure",
    response_class=HTMLResponse,
    include_in_schema=False,
)
def esewa_failure() -> HTMLResponse:
    return HTMLResponse(
        "<!doctype html><html><body><h1>Payment was not completed</h1>"
        "<p>Return to Smart Krishi to try again.</p></body></html>"
    )


@router.post("/payments/esewa/verify", response_model=OrderOut)
async def verify_payment(
    payload: EsewaVerifyRequest,
    db: Session = Depends(get_db),
    buyer: User = Depends(require_roles("buyer")),
    settings: Settings = Depends(get_settings),
) -> OrderOut:
    try:
        return await verify_esewa(db, buyer, payload.transaction_uuid, settings)
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=409, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc


@router.post("/reviews", response_model=ReviewOut, status_code=status.HTTP_201_CREATED)
def submit_review(
    payload: ReviewCreate,
    db: Session = Depends(get_db),
    buyer: User = Depends(require_roles("buyer")),
) -> ReviewOut:
    try:
        return create_review(db, buyer, payload.model_dump())
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except PermissionError as exc:
        raise HTTPException(status_code=403, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc


@router.get("/reviews", response_model=list[ReviewOut])
def reviews(
    seller_id: str | None = None,
    product_id: str | None = None,
    db: Session = Depends(get_db),
    _user: User = Depends(get_current_user),
) -> list[ReviewOut]:
    if not seller_id and not product_id:
        raise HTTPException(
            status_code=422,
            detail="Provide seller_id or product_id",
        )
    return list_reviews(db, seller_id, product_id)
