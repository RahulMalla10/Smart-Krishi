import asyncio

import httpx


class WeatherProviderError(RuntimeError):
    pass


async def fetch_weather(
    lat: float,
    lon: float,
    api_key: str,
) -> dict[str, object]:
    current_url = "https://api.openweathermap.org/data/2.5/weather"
    forecast_url = "https://api.openweathermap.org/data/2.5/forecast"
    params = {"lat": lat, "lon": lon, "appid": api_key, "units": "metric"}
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            current_response, forecast_response = await asyncio.gather(
                client.get(current_url, params=params),
                client.get(forecast_url, params=params),
            )
    except httpx.HTTPError as exc:
        raise WeatherProviderError("Unable to reach weather provider") from exc
    if current_response.status_code != 200 or forecast_response.status_code != 200:
        raise WeatherProviderError("Weather provider request failed")

    try:
        current = current_response.json()
        forecast = forecast_response.json()
        current_weather = current["weather"][0]
        wind = current.get("wind", {}).get("speed", 0)
        daily: dict[str, list[dict[str, object]]] = {}
        for entry in forecast.get("list", []):
            day = entry["dt_txt"].split(" ")[0]
            daily.setdefault(day, []).append(entry)
        forecast_days = []
        for day, entries in list(sorted(daily.items()))[:7]:
            temps = [entry["main"]["temp"] for entry in entries]
            weather_entry = entries[len(entries) // 2]["weather"][0]
            forecast_days.append(
                {
                    "date": day,
                    "temp_min_c": min(temps),
                    "temp_max_c": max(temps),
                    "summary": weather_entry.get("description", ""),
                    "icon": weather_entry.get("icon", "01d"),
                }
            )
    except (KeyError, IndexError, TypeError, ValueError) as exc:
        raise WeatherProviderError("Weather provider returned invalid data") from exc
    return {
        "location_label": current.get("name", "Local area"),
        "current": {
            "summary": current_weather.get("description", ""),
            "temp_c": current["main"]["temp"],
            "humidity": current["main"]["humidity"],
            "wind_kph": wind * 3.6,
        },
        "daily": forecast_days,
    }
