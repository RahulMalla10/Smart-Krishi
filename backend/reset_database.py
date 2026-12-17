"""Delete application data while preserving the database schema and migrations."""

import argparse
import os
import shutil
from pathlib import Path

from sqlalchemy import MetaData, create_engine, inspect, make_url
from sqlalchemy.engine import Engine

BACKEND_DIR = Path(__file__).resolve().parent


def database_url() -> str:
    configured_url = os.environ.get("DATABASE_URL")
    if configured_url:
        return configured_url

    env_file = BACKEND_DIR / ".env"
    if env_file.exists():
        for line in env_file.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line.startswith("export "):
                line = line[7:].lstrip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            name, value = line.split("=", 1)
            if name.strip() == "DATABASE_URL":
                value = value.strip()
                if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
                    value = value[1:-1]
                return value

    return "sqlite:///./smartkrishi.db"


def create_app_engine() -> Engine:
    url = make_url(database_url())
    if url.drivername in {"postgres", "postgresql"}:
        url = url.set(drivername="postgresql+psycopg")
    if (
        url.get_backend_name() == "sqlite"
        and url.database
        and url.database != ":memory:"
        and not Path(url.database).is_absolute()
    ):
        url = url.set(database=str((BACKEND_DIR / url.database).resolve()))
    connect_args = (
        {"check_same_thread": False} if url.get_backend_name() == "sqlite" else {}
    )
    return create_engine(url, pool_pre_ping=True, connect_args=connect_args)


def upload_directory() -> Path:
    configured_directory = os.environ.get("UPLOAD_DIRECTORY")
    if not configured_directory:
        env_file = BACKEND_DIR / ".env"
        if env_file.exists():
            for line in env_file.read_text(encoding="utf-8").splitlines():
                line = line.strip()
                if line.startswith("export "):
                    line = line[7:].lstrip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                name, value = line.split("=", 1)
                if name.strip() == "UPLOAD_DIRECTORY":
                    configured_directory = value.strip()
                    if (
                        len(configured_directory) >= 2
                        and configured_directory[0] == configured_directory[-1]
                        and configured_directory[0] in "\"'"
                    ):
                        configured_directory = configured_directory[1:-1]
                    break

    path = Path(configured_directory or "./uploads")
    if not path.is_absolute():
        path = BACKEND_DIR / path
    return path.resolve()


def reset_uploads(directory: Path) -> int:
    deleted_entries = 0
    directory.mkdir(parents=True, exist_ok=True)
    for entry in directory.iterdir():
        if entry.is_symlink() or entry.is_file():
            entry.unlink()
        elif entry.is_dir():
            shutil.rmtree(entry)
        deleted_entries += 1
    return deleted_entries


def reset_data(engine: Engine) -> dict[str, int]:
    deleted_rows: dict[str, int] = {}
    with engine.begin() as connection:
        tables = set(inspect(connection).get_table_names())
        tables.discard("alembic_version")
        metadata = MetaData()
        metadata.reflect(bind=connection, only=tables)
        for table in reversed(metadata.sorted_tables):
            result = connection.execute(table.delete())
            deleted_rows[table.name] = result.rowcount or 0
    return deleted_rows


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Delete all application data but keep tables and migration history."
    )
    parser.add_argument(
        "--confirm",
        action="store_true",
        help="confirm deletion from the database configured in backend/.env",
    )
    args = parser.parse_args()
    if not args.confirm:
        parser.error(
            "This permanently deletes application data; pass --confirm to proceed."
        )

    engine = create_app_engine()
    try:
        deleted_rows = reset_data(engine)
    finally:
        engine.dispose()

    deleted_upload_entries = reset_uploads(upload_directory())

    for table_name, row_count in deleted_rows.items():
        print(f"{table_name}: deleted {row_count} row(s)")
    print(f"Uploads: deleted {deleted_upload_entries} entry/entries")
    print(
        "Application data and uploads deleted. Database tables and migration history were preserved."
    )


if __name__ == "__main__":
    main()
