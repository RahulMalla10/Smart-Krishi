import base64
import hashlib
import hmac
import json
import logging
from datetime import datetime, timedelta, timezone
from uuid import uuid4

from sqlalchemy import or_, select, update
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.models.marketplace import Order, Product, SellerReview
from app.models.user import User

PENDING_ORDER_TTL = timedelta(hours=2)
logger = logging.getLogger(__name__)


def serialize_product(product: Product) -> dict[str, object]:
    return {
        "id": product.id,
        "name": product.name,
        "name_ne": product.name_ne,
        "category": product.category,
        "image_paths": json.loads(product.image_paths),
        "stock_quantity": product.stock_quantity,
        "stock_unit": product.stock_unit,
        "price_npr": product.price_npr,
        "seller_id": product.seller_id,
        "seller_name": product.seller.shop_name or product.seller.full_name,
        "created_at": product.created_at,
    }


def list_products(
    db: Session,
    category: str | None,
    search: str | None = None,
    min_price: float | None = None,
    max_price: float | None = None,
) -> list[Product]:
    release_expired_orders(db)
    query = select(Product).where(Product.stock_quantity > 0)
    if category and category != "all":
        query = query.where(Product.category == category)
    if search and search.strip():
        pattern = f"%{search.strip()}%"
        query = query.join(User, User.id == Product.seller_id).where(
            or_(
                Product.name.ilike(pattern),
                Product.name_ne.ilike(pattern),
                User.shop_name.ilike(pattern),
                User.full_name.ilike(pattern),
            )
        )
    if min_price is not None:
        query = query.where(Product.price_npr >= min_price)
    if max_price is not None:
        query = query.where(Product.price_npr <= max_price)
    query = query.order_by(Product.created_at.desc())
    return list(db.scalars(query))


def create_product(
    db: Session,
    seller: User,
    *,
    name: str,
    name_ne: str | None,
    category: str,
    image_paths: list[str],
    stock_quantity: float,
    stock_unit: str,
    price_npr: float,
) -> Product:
    product = Product(
        name=name.strip(),
        name_ne=name_ne.strip() if name_ne else None,
        category=category,
        image_paths=json.dumps(image_paths),
        stock_quantity=stock_quantity,
        stock_unit=stock_unit,
        price_npr=price_npr,
        seller_id=seller.id,
    )
    db.add(product)
    db.commit()
    db.refresh(product)
    return product


def update_product(
    db: Session,
    seller: User,
    product_id: str,
    *,
    name: str,
    name_ne: str | None,
    category: str,
    stock_quantity: float,
    stock_unit: str,
    price_npr: float,
) -> Product:
    product = db.scalar(
        select(Product).where(
            Product.id == product_id,
            Product.seller_id == seller.id,
        )
    )
    if product is None:
        raise LookupError("Product not found")
    product.name = name.strip()
    product.name_ne = name_ne.strip() if name_ne else None
    product.category = category
    product.stock_quantity = stock_quantity
    product.stock_unit = stock_unit.strip()
    product.price_npr = price_npr
    db.commit()
    db.refresh(product)
    return product


def create_order(db: Session, buyer: User, payload: dict[str, object]) -> Order:
    release_expired_orders(db)
    product = db.get(Product, str(payload["product_id"]))
    if product is None or product.stock_quantity <= 0:
        raise LookupError("Product is unavailable")
    quantity = float(payload["quantity"])
    if product.seller_id == buyer.id:
        raise PermissionError("You cannot order your own listing")
    if quantity > product.stock_quantity:
        raise ValueError("Requested quantity exceeds available stock")
    reservation = db.execute(
        update(Product)
        .where(Product.id == product.id, Product.stock_quantity >= quantity)
        .values(stock_quantity=Product.stock_quantity - quantity)
    )
    if reservation.rowcount != 1:
        db.rollback()
        raise ValueError("Requested quantity exceeds available stock")
    order = Order(
        product_id=product.id,
        buyer_id=buyer.id,
        quantity=quantity,
        unit=product.stock_unit,
        unit_price_npr=product.price_npr,
        total_npr=round(quantity * product.price_npr, 2),
        buyer_name=str(payload["buyer_name"]).strip(),
        buyer_phone=str(payload["buyer_phone"]).strip(),
        buyer_address=str(payload["buyer_address"]).strip(),
        buyer_landmark=str(payload["buyer_landmark"]).strip() or None
        if payload.get("buyer_landmark")
        else None,
        payment_status="pending",
    )
    db.add(order)
    db.commit()
    db.refresh(order)
    return order


def initiate_esewa(
    db: Session,
    buyer: User,
    order_id: str,
    settings: Settings,
    api_base_url: str | None = None,
) -> tuple[Order, str]:
    release_expired_orders(db)
    order = db.scalar(select(Order).where(Order.id == order_id, Order.buyer_id == buyer.id))
    if order is None:
        raise LookupError("Order not found")
    if order.payment_status != "pending":
        raise ValueError("Order is not awaiting payment")
    secret = settings.esewa_secret_key.get_secret_value()
    if not secret:
        raise RuntimeError("eSewa sandbox secret is not configured on the backend")

    transaction_uuid = order.esewa_ref or str(uuid4())
    order.esewa_ref = transaction_uuid
    db.commit()
    checkout_token = _checkout_token(buyer.id, order.id, transaction_uuid, settings)
    base_url = (api_base_url or settings.public_api_base_url).rstrip("/")
    checkout_url = (
        f"{base_url}/api/v1/payments/esewa/checkout/{checkout_token}"
    )
    return order, checkout_url


def _checkout_token(
    user_id: str,
    order_id: str,
    transaction_uuid: str,
    settings: Settings,
) -> str:
    from jose import jwt

    return jwt.encode(
        {
            "sub": user_id,
            "order_id": order_id,
            "transaction_uuid": transaction_uuid,
            "exp": datetime.now(timezone.utc) + timedelta(minutes=15),
        },
        settings.secret_key.get_secret_value(),
        algorithm="HS256",
    )


def esewa_checkout_fields(
    order: Order,
    settings: Settings,
    api_base_url: str | None = None,
) -> dict[str, str]:
    secret = settings.esewa_secret_key.get_secret_value()
    if not secret:
        raise RuntimeError("eSewa sandbox secret is not configured on the backend")
    transaction_uuid = order.esewa_ref
    if not transaction_uuid:
        raise ValueError("Order has no eSewa transaction")
    amount = f"{order.total_npr:.2f}"
    signed_fields = "total_amount,transaction_uuid,product_code"
    message = (
        f"total_amount={amount},transaction_uuid={transaction_uuid},"
        f"product_code={settings.esewa_product_code}"
    )
    signature = base64.b64encode(
        hmac.new(secret.encode(), message.encode(), hashlib.sha256).digest()
    ).decode()
    base_url = (api_base_url or settings.public_api_base_url).rstrip("/")
    return {
        "amount": amount,
        "tax_amount": "0",
        "total_amount": amount,
        "transaction_uuid": transaction_uuid,
        "product_code": settings.esewa_product_code,
        "product_service_charge": "0",
        "product_delivery_charge": "0",
        "success_url": (
            f"{base_url}/api/v1/payments/esewa/return"
        ),
        "failure_url": (
            f"{base_url}/api/v1/payments/esewa/failure"
        ),
        "signed_field_names": signed_fields,
        "signature": signature,
    }


def decode_esewa_return(data: str, settings: Settings) -> dict[str, object]:
    try:
        encoded = data.replace(" ", "+")
        decoded = base64.b64decode(
            encoded + "=" * (-len(encoded) % 4),
            validate=True,
        )
        payload = json.loads(decoded)
    except ValueError as exc:
        raise ValueError("Invalid eSewa payment response") from exc
    if not isinstance(payload, dict):
        raise ValueError("Invalid eSewa payment response")

    signed_names = payload.get("signed_field_names")
    signature = payload.get("signature")
    if not isinstance(signed_names, str) or not isinstance(signature, str):
        raise ValueError("eSewa response signature is missing")
    fields = signed_names.split(",")
    required_fields = {
        "transaction_code",
        "status",
        "total_amount",
        "transaction_uuid",
        "product_code",
        "signed_field_names",
    }
    if (
        len(fields) != len(set(fields))
        or len(fields) > 20
        or any(not field or field.strip() != field for field in fields)
        or not required_fields.issubset(fields)
        or any(field not in payload for field in fields)
    ):
        raise ValueError("eSewa response signature fields are invalid")

    message = ",".join(f"{field}={payload[field]}" for field in fields)
    secret = settings.esewa_secret_key.get_secret_value()
    expected_signature = base64.b64encode(
        hmac.new(secret.encode(), message.encode(), hashlib.sha256).digest()
    ).decode()
    if not hmac.compare_digest(signature, expected_signature):
        raise ValueError("eSewa response signature is invalid")
    if (
        payload.get("status") != "COMPLETE"
        or payload.get("product_code") != settings.esewa_product_code
        or not isinstance(payload.get("transaction_uuid"), str)
    ):
        raise ValueError("eSewa did not return a completed payment")
    return payload


async def verify_esewa(
    db: Session,
    buyer: User,
    transaction_uuid: str,
    settings: Settings,
) -> Order:
    order = db.scalar(
        select(Order).where(
            Order.esewa_ref == transaction_uuid,
            Order.buyer_id == buyer.id,
        )
    )
    if order is None:
        raise LookupError("Payment transaction not found")
    return await _confirm_esewa_order(db, order, settings)


async def confirm_esewa_callback(
    db: Session,
    transaction_uuid: str,
    settings: Settings,
) -> Order:
    release_expired_orders(db)
    order = db.scalar(select(Order).where(Order.esewa_ref == transaction_uuid))
    if order is None:
        raise LookupError("Payment transaction not found")
    return await _confirm_esewa_order(db, order, settings)


async def _confirm_esewa_order(
    db: Session,
    order: Order,
    settings: Settings,
) -> Order:
    import httpx

    if order.payment_status != "pending":
        if order.payment_status == "paid":
            return order
        raise ValueError("Order is no longer awaiting payment")
    if order.esewa_ref is None:
        raise ValueError("Order has no eSewa transaction")
    async with httpx.AsyncClient(timeout=15) as client:
        try:
            response = await client.get(
                settings.esewa_status_url,
                params={
                    "product_code": settings.esewa_product_code,
                    "total_amount": f"{order.total_npr:.2f}",
                    "transaction_uuid": order.esewa_ref,
                },
            )
        except httpx.HTTPError as exc:
            logger.exception(
                "Could not reach eSewa payment status endpoint (%s)",
                settings.esewa_status_url,
            )
            raise RuntimeError("Unable to reach eSewa for payment verification") from exc
    if response.status_code >= 400:
        raise RuntimeError("Unable to verify payment with eSewa")
    try:
        result = response.json()
    except ValueError as exc:
        raise RuntimeError("eSewa returned an invalid payment status") from exc
    if not isinstance(result, dict):
        raise RuntimeError("eSewa returned an invalid payment status")
    if result.get("error_message") or result.get("code") == 0:
        raise RuntimeError("eSewa payment status service is unavailable")
    if result.get("status") != "COMPLETE":
        raise ValueError("eSewa has not confirmed this payment")
    try:
        confirmed_amount = float(str(result["total_amount"]).replace(",", ""))
    except (KeyError, TypeError, ValueError) as exc:
        raise ValueError("eSewa returned an invalid transaction status") from exc
    if (
        result.get("transaction_uuid") != order.esewa_ref
        or result.get("product_code") != settings.esewa_product_code
        or round(confirmed_amount, 2) != round(order.total_npr, 2)
    ):
        raise ValueError("eSewa transaction details do not match the order")

    order = db.scalar(
        select(Order).where(Order.id == order.id).with_for_update()
    )
    if order is None:
        raise LookupError("Order not found")
    if order.payment_status == "paid":
        return order
    if order.payment_status != "pending":
        raise ValueError("Order is no longer awaiting payment")
    order.payment_status = "paid"
    db.commit()
    db.refresh(order)
    return order


def release_expired_orders(db: Session) -> None:
    now = datetime.now(timezone.utc)
    cutoff = now - PENDING_ORDER_TTL
    pending = db.scalars(
        select(Order)
        .where(Order.payment_status == "pending")
        .with_for_update()
    )
    changed = False
    for order in pending:
        created_at = (
            order.created_at.replace(tzinfo=timezone.utc)
            if order.created_at.tzinfo is None
            else order.created_at
        )
        if created_at >= cutoff:
            continue
        product = db.get(Product, order.product_id)
        if product is not None:
            product.stock_quantity += order.quantity
        order.payment_status = "expired"
        changed = True
    if changed:
        db.commit()


def create_review(db: Session, buyer: User, payload: dict[str, object]) -> SellerReview:
    seller_id = str(payload["seller_id"])
    if seller_id == buyer.id:
        raise PermissionError("You cannot review your own seller account")
    if db.get(User, seller_id) is None:
        raise LookupError("Seller not found")
    product_id = payload.get("product_id")
    if product_id is not None:
        product = db.get(Product, str(product_id))
        if product is None or product.seller_id != seller_id:
            raise ValueError("Product does not belong to this seller")
    purchase_query = (
        select(Order.id)
        .join(Product, Product.id == Order.product_id)
        .where(
            Order.buyer_id == buyer.id,
            Order.payment_status == "paid",
            Product.seller_id == seller_id,
        )
    )
    if product_id is not None:
        purchase_query = purchase_query.where(Order.product_id == str(product_id))
    if db.scalar(purchase_query.limit(1)) is None:
        raise PermissionError("A paid purchase is required to review this seller")

    existing_review = select(SellerReview.id).where(
        SellerReview.buyer_id == buyer.id,
        SellerReview.seller_id == seller_id,
    )
    if product_id is None:
        existing_review = existing_review.where(SellerReview.product_id.is_(None))
    else:
        existing_review = existing_review.where(
            SellerReview.product_id == str(product_id)
        )
    if db.scalar(existing_review.limit(1)) is not None:
        raise ValueError("You have already reviewed this purchase")

    review = SellerReview(
        seller_id=seller_id,
        buyer_id=buyer.id,
        product_id=str(product_id) if product_id else None,
        rating=int(payload["rating"]),
        comment=str(payload["comment"]).strip() or None if payload.get("comment") else None,
    )
    db.add(review)
    db.commit()
    db.refresh(review)
    return review


def list_reviews(
    db: Session,
    seller_id: str | None,
    product_id: str | None = None,
) -> list[SellerReview]:
    query = select(SellerReview)
    if seller_id:
        query = query.where(SellerReview.seller_id == seller_id)
    if product_id:
        query = query.where(SellerReview.product_id == product_id)
    return list(db.scalars(query.order_by(SellerReview.created_at.desc())))


def seller_dashboard(db: Session, seller_id: str) -> dict[str, object]:
    products = list(
        db.scalars(
            select(Product).where(Product.seller_id == seller_id).order_by(Product.created_at.desc())
        )
    )
    orders = list(
        db.scalars(
            select(Order)
            .join(Product, Product.id == Order.product_id)
            .where(Product.seller_id == seller_id, Order.payment_status == "paid")
            .order_by(Order.created_at.desc())
        )
    )
    product_by_id = {product.id: product for product in products}
    revenue: dict[str, float] = {}
    units: dict[str, float] = {}
    for order in orders:
        revenue[order.product_id] = revenue.get(order.product_id, 0) + order.total_npr
        units[order.product_id] = units.get(order.product_id, 0) + order.quantity
    top = sorted(revenue, key=revenue.get, reverse=True)[:5]

    today = datetime.now(timezone.utc).date()
    last_week = {today - timedelta(days=offset) for offset in range(7)}
    by_day: dict[str, dict[str, float | int]] = {
        day.isoformat(): {"revenue_npr": 0.0, "order_count": 0}
        for day in sorted(last_week)
    }
    for order in orders:
        created_at = order.created_at
        day = created_at.date().isoformat()
        if day in by_day:
            by_day[day]["revenue_npr"] += order.total_npr
            by_day[day]["order_count"] += 1

    order_details = []
    for order in orders:
        product = product_by_id.get(order.product_id)
        order_details.append(
            {
                "id": order.id,
                "product_id": order.product_id,
                "product_name": product.name if product else "",
                "product_name_ne": product.name_ne if product else None,
                "quantity": order.quantity,
                "unit": order.unit,
                "total_npr": order.total_npr,
                "buyer_name": order.buyer_name,
                "buyer_phone": order.buyer_phone,
                "buyer_address": order.buyer_address,
                "buyer_landmark": order.buyer_landmark,
                "esewa_ref": order.esewa_ref,
                "created_at": order.created_at,
            }
        )
    return {
        "total_revenue_npr": sum(order.total_npr for order in orders),
        "order_count": len(orders),
        "active_listings": sum(product.stock_quantity > 0 for product in products),
        "low_stock_count": sum(0 < product.stock_quantity <= 5 for product in products),
        "out_of_stock_count": sum(product.stock_quantity <= 0 for product in products),
        "sales_trend": [
            {"date": date, **values} for date, values in sorted(by_day.items())
        ],
        "top_products": [
            {
                "product_id": product_id,
                "name": product_by_id[product_id].name,
                "name_ne": product_by_id[product_id].name_ne,
                "revenue_npr": revenue[product_id],
                "units_sold": units[product_id],
            }
            for product_id in top
            if product_id in product_by_id
        ],
        "inventory": [serialize_product(product) for product in products],
        "orders": order_details,
    }
