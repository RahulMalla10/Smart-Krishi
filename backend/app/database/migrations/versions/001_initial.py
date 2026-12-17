"""Create additive Smart Krishi API tables.

Revision ID: 001_initial
"""

from alembic import op

from app.database.base import Base
from app.models import disease_scan, marketplace, profile, user  # noqa: F401

revision = "001_initial"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    Base.metadata.create_all(bind=op.get_bind())


def downgrade() -> None:
    bind = op.get_bind()
    for table in (
        "app_disease_scans",
        "app_seller_reviews",
        "app_orders",
        "app_products",
        "app_farmer_profiles",
        "app_otp_challenges",
        "app_users",
    ):
        if table in Base.metadata.tables:
            Base.metadata.tables[table].drop(bind=bind, checkfirst=True)
