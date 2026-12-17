"""Add password accounts and seller email verification.

Revision ID: 003_email_accounts
Revises: 002_refresh_sessions
"""

import sqlalchemy as sa
from alembic import op

revision = "003_email_accounts"
down_revision = "002_refresh_sessions"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    tables = set(inspector.get_table_names())
    if "app_users" not in tables:
        raise RuntimeError("The initial Smart Krishi migration must run first")

    columns = {column["name"] for column in inspector.get_columns("app_users")}
    additions = (
        ("email", sa.String(length=320), True),
        ("full_name", sa.String(length=160), True),
        ("password_hash", sa.String(length=512), True),
        ("email_verified", sa.Boolean(), False),
        ("shop_name", sa.String(length=160), True),
        ("pan_number", sa.String(length=9), True),
    )
    for name, type_, nullable in additions:
        if name in columns:
            continue
        op.add_column(
            "app_users",
            sa.Column(
                name,
                type_,
                nullable=nullable,
                server_default=sa.false() if name == "email_verified" else None,
            ),
        )

    user_indexes = {index["name"] for index in inspector.get_indexes("app_users")}
    if "ix_app_users_email" not in user_indexes:
        op.create_index("ix_app_users_email", "app_users", ["email"], unique=True)
    op.execute(
        sa.text(
            "UPDATE app_users SET role = 'buyer' "
            "WHERE role = 'seller' AND email_verified = false"
        )
    )

    if "app_seller_email_verifications" not in tables:
        op.create_table(
            "app_seller_email_verifications",
            sa.Column("token_hash", sa.String(length=64), primary_key=True),
            sa.Column("email", sa.String(length=320), nullable=False),
            sa.Column("purpose", sa.String(length=24), nullable=False),
            sa.Column("user_id", sa.String(length=36), nullable=True),
            sa.Column("registration_data", sa.Text(), nullable=True),
            sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
            sa.Column("used_at", sa.DateTime(timezone=True), nullable=True),
            sa.Column(
                "created_at",
                sa.DateTime(timezone=True),
                server_default=sa.func.now(),
                nullable=False,
            ),
            sa.ForeignKeyConstraint(["user_id"], ["app_users.id"]),
        )
    verification_indexes = {
        index["name"]
        for index in sa.inspect(bind).get_indexes("app_seller_email_verifications")
    }
    if "ix_app_seller_email_verifications_email" not in verification_indexes:
        op.create_index(
            "ix_app_seller_email_verifications_email",
            "app_seller_email_verifications",
            ["email"],
        )
    if "ix_app_seller_email_verifications_user_id" not in verification_indexes:
        op.create_index(
            "ix_app_seller_email_verifications_user_id",
            "app_seller_email_verifications",
            ["user_id"],
        )


def downgrade() -> None:
    tables = set(sa.inspect(op.get_bind()).get_table_names())
    if "app_seller_email_verifications" not in tables:
        return
    op.drop_index(
        "ix_app_seller_email_verifications_user_id",
        table_name="app_seller_email_verifications",
    )
    op.drop_index(
        "ix_app_seller_email_verifications_email",
        table_name="app_seller_email_verifications",
    )
    op.drop_table("app_seller_email_verifications")
    user_indexes = {
        index["name"] for index in sa.inspect(op.get_bind()).get_indexes("app_users")
    }
    if "ix_app_users_email" in user_indexes:
        op.drop_index("ix_app_users_email", table_name="app_users")
    user_columns = {
        column["name"] for column in sa.inspect(op.get_bind()).get_columns("app_users")
    }
    for column in ("pan_number", "shop_name", "email_verified", "password_hash", "full_name", "email"):
        if column in user_columns:
            op.drop_column("app_users", column)
