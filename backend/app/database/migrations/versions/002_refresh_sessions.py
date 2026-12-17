"""Add rotating refresh sessions.

Revision ID: 002_refresh_sessions
Revises: 001_initial
"""

from alembic import op

from app.database.base import Base
from app.models import disease_scan, marketplace, profile, user  # noqa: F401

revision = "002_refresh_sessions"
down_revision = "001_initial"
branch_labels = None
depends_on = None


def upgrade() -> None:
    Base.metadata.create_all(bind=op.get_bind())


def downgrade() -> None:
    Base.metadata.tables["app_refresh_sessions"].drop(
        bind=op.get_bind(),
        checkfirst=True,
    )
