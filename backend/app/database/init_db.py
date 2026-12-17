from app.database.base import Base
from app.database.session import engine
from app.models import disease_scan, marketplace, profile, user  # noqa: F401


def initialize_database() -> None:
    Base.metadata.create_all(bind=engine)
