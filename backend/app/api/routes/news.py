from fastapi import APIRouter, HTTPException, Query

from app.services.news_service import NewsProviderError, fetch_agriculture_news

router = APIRouter(prefix="/news", tags=["news"])


@router.get("")
async def list_news(
    limit: int = Query(default=24, ge=1, le=50),
) -> list[dict[str, object]]:
    try:
        return await fetch_agriculture_news(limit)
    except NewsProviderError as exc:
        raise HTTPException(status_code=502, detail=str(exc)) from exc
