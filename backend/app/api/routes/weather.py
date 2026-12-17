from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.config import Settings, get_settings
from app.services.weather_service import WeatherProviderError, fetch_weather

router = APIRouter(prefix="/weather", tags=["weather"])


@router.get("")
async def weather(
    lat: float = Query(27.7172, ge=-90, le=90),
    lon: float = Query(85.3240, ge=-180, le=180),
    settings: Settings = Depends(get_settings),
) -> dict[str, object]:
    api_key = settings.openweather_api_key.get_secret_value()
    if not api_key:
        raise HTTPException(status_code=503, detail="Weather service is not configured")
    try:
        return await fetch_weather(lat, lon, api_key)
    except WeatherProviderError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc
