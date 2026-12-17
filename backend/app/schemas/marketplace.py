from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field, field_validator


class ProductOut(BaseModel):
    id: str
    name: str
    name_ne: str | None
    category: Literal["vegetables", "fruits", "dairy"]
    image_paths: list[str]
    stock_quantity: float
    stock_unit: str
    price_npr: float
    seller_id: str
    seller_name: str | None = None
    created_at: datetime


class ProductUpdate(BaseModel):
    name: str = Field(min_length=1, max_length=160)
    name_ne: str | None = Field(default=None, max_length=160)
    category: Literal["vegetables", "fruits", "dairy"]
    stock_quantity: float = Field(gt=0)
    stock_unit: str = Field(min_length=1, max_length=16)
    price_npr: float = Field(gt=0)

    @field_validator("name", "stock_unit")
    @classmethod
    def trim_required_text(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("This field cannot be blank")
        return value

    @field_validator("name_ne")
    @classmethod
    def trim_optional_name(cls, value: str | None) -> str | None:
        return value.strip() or None if value is not None else None


class OrderCreate(BaseModel):
    product_id: str
    quantity: float = Field(gt=0)
    buyer_name: str = Field(min_length=1, max_length=160)
    buyer_phone: str = Field(min_length=8, max_length=20)
    buyer_address: str = Field(min_length=1, max_length=1000)
    buyer_landmark: str | None = Field(default=None, max_length=200)


class OrderOut(BaseModel):
    model_config = {"from_attributes": True}

    id: str
    product_id: str
    buyer_id: str
    quantity: float
    unit: str
    unit_price_npr: float
    total_npr: float
    buyer_name: str
    buyer_phone: str
    buyer_address: str
    buyer_landmark: str | None
    payment_status: str
    esewa_ref: str | None
    created_at: datetime


class ReviewCreate(BaseModel):
    seller_id: str
    product_id: str | None = None
    rating: int = Field(ge=1, le=5)
    comment: str | None = Field(default=None, max_length=2000)


class ReviewOut(BaseModel):
    model_config = {"from_attributes": True}

    id: str
    seller_id: str
    buyer_id: str
    product_id: str | None
    rating: int
    comment: str | None
    created_at: datetime


class ProductSales(BaseModel):
    product_id: str
    name: str
    name_ne: str | None
    revenue_npr: float
    units_sold: float


class SellerDashboard(BaseModel):
    total_revenue_npr: float
    order_count: int
    active_listings: int
    low_stock_count: int
    out_of_stock_count: int
    sales_trend: list[dict[str, float | str | int]]
    top_products: list[ProductSales]
    inventory: list[ProductOut]
    orders: list[dict[str, object]]


class EsewaInitiateRequest(BaseModel):
    order_id: str


class EsewaInitiateResponse(BaseModel):
    checkout_url: str
    transaction_uuid: str
    form_url: str
    form_fields: dict[str, str]


class EsewaVerifyRequest(BaseModel):
    transaction_uuid: str
