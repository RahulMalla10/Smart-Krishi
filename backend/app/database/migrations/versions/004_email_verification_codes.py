"""Use expiring email verification codes.

Revision ID: 004_email_verification_codes
Revises: 003_email_accounts
"""

import sqlalchemy as sa
from alembic import op

revision = "004_email_verification_codes"
down_revision = "003_email_accounts"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    table = "app_seller_email_verifications"
    columns = {column["name"] for column in inspector.get_columns(table)}
    if "token_hash" in columns and "code_hash" not in columns:
        op.alter_column(
            table,
            "token_hash",
            new_column_name="code_hash",
            existing_type=sa.String(length=64),
            existing_nullable=False,
        )
    if "attempts" not in columns:
        op.add_column(
            table,
            sa.Column("attempts", sa.Integer(), server_default="0", nullable=False),
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    table = "app_seller_email_verifications"
    columns = {column["name"] for column in inspector.get_columns(table)}
    if "attempts" in columns:
        op.drop_column(table, "attempts")
    if "code_hash" in columns and "token_hash" not in columns:
        op.alter_column(
            table,
            "code_hash",
            new_column_name="token_hash",
            existing_type=sa.String(length=64),
            existing_nullable=False,
        )
