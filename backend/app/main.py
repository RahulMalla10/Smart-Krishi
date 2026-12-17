from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from app.api.routes import auth, disease, marketplace, news, profile, seller, weather
from app.core.config import get_settings
from app.database.init_db import initialize_database


@asynccontextmanager
async def lifespan(_: FastAPI):
    settings = get_settings()
    settings.upload_directory.mkdir(parents=True, exist_ok=True)
    initialize_database()
    yield


settings = get_settings()
app = FastAPI(
    title="Smart Krishi API",
    description=(
        "Authentication, marketplace, farm profile, disease history, "
        "agriculture news, and weather APIs."
    ),
    version="1.0.0",
    lifespan=lifespan,
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.allowed_origins,
    allow_origin_regex=(
        r"^https?://(?:localhost|127\.0\.0\.1)(?::\d+)?$"
        if settings.app_env == "development"
        else None
    ),
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router, prefix="/api/v1")
app.include_router(profile.router, prefix="/api/v1")
app.include_router(marketplace.router, prefix="/api/v1")
app.include_router(seller.router, prefix="/api/v1")
app.include_router(disease.router, prefix="/api/v1")
app.include_router(news.router, prefix="/api/v1")
app.include_router(weather.router, prefix="/api/v1")


@app.get("/health", tags=["health"])
def health() -> dict[str, str]:
    return {"status": "ok"}


upload_path: Path = settings.upload_directory
app.mount("/uploads", StaticFiles(directory=upload_path, check_dir=False), name="uploads")
