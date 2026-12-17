import asyncio
import html
import logging
import re
import xml.etree.ElementTree as ET
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime

import httpx

logger = logging.getLogger(__name__)

NEWS_FEEDS = (
    ("Online Khabar", "https://www.onlinekhabar.com/feed"),
    ("Ekantipur", "https://ekantipur.com/rss"),
    ("Ratopati", "https://www.ratopati.com/feed"),
    ("Setopati", "https://www.setopati.com/feed"),
    ("News24", "https://www.newsn24.com/feed/"),
)
AGRICULTURE_KEYWORDS = (
    "कृषि",
    "किसान",
    "खेती",
    "बाली",
    "मौसम",
    "बीउ",
    "दूध",
    "तरकारी",
    "फलफूल",
    "agriculture",
    "farmer",
    "farming",
    "crop",
    "harvest",
    "livestock",
    "dairy",
    "paddy",
    "monsoon",
)


class NewsProviderError(RuntimeError):
    pass


def _local_name(tag: str) -> str:
    return tag.rsplit("}", 1)[-1].lower()


def _text(element: ET.Element, *names: str) -> str:
    name_set = {name.lower() for name in names}
    for child in element:
        if _local_name(child.tag) in name_set:
            return child.attrib.get("href", "") or "".join(child.itertext()).strip()
    return ""


def _clean(raw: str) -> str:
    return html.unescape(re.sub(r"<[^>]*>", "", raw)).strip()


def _parse_date(raw: str) -> datetime | None:
    if not raw:
        return None
    try:
        return parsedate_to_datetime(raw)
    except (TypeError, ValueError):
        try:
            return datetime.fromisoformat(raw.replace("Z", "+00:00"))
        except ValueError:
            return None


def _published_timestamp(item: dict[str, object]) -> float:
    published = item["published_at"]
    if not isinstance(published, str):
        return 0
    date = _parse_date(published)
    if date is None:
        return 0
    if date.tzinfo is None:
        date = date.replace(tzinfo=timezone.utc)
    return date.timestamp()


def parse_feed(content: bytes, source: str) -> list[dict[str, object]]:
    root = ET.fromstring(content)
    items: list[dict[str, object]] = []
    for entry in root.iter():
        if _local_name(entry.tag) not in {"item", "entry"}:
            continue
        title = _clean(_text(entry, "title"))
        if not title:
            continue
        published = _parse_date(_text(entry, "pubDate", "published", "updated"))
        items.append(
            {
                "title": title,
                "link": _text(entry, "link") or _text(entry, "guid", "id"),
                "summary": _clean(_text(entry, "description", "summary", "content")),
                "published_at": published.isoformat() if published else None,
                "source": source,
            }
        )
    return items


async def _fetch_feed(
    client: httpx.AsyncClient,
    source: str,
    url: str,
) -> tuple[bool, list[dict[str, object]]]:
    try:
        response = await client.get(url)
        response.raise_for_status()
        return True, parse_feed(response.content, source)
    except (httpx.HTTPError, ET.ParseError) as exc:
        logger.warning("Unable to load news feed %s: %s", source, exc)
        return False, []


async def fetch_agriculture_news(limit: int) -> list[dict[str, object]]:
    async with httpx.AsyncClient(
        timeout=10,
        headers={"User-Agent": "KrishiSmart/1.0"},
        follow_redirects=True,
    ) as client:
        results = await asyncio.gather(
            *(_fetch_feed(client, source, url) for source, url in NEWS_FEEDS)
        )

    batches = [items for successful, items in results if successful]
    if not batches:
        raise NewsProviderError("Agriculture news sources are currently unavailable")

    merged: list[dict[str, object]] = []
    seen_titles: set[str] = set()
    for batch in batches:
        for item in batch:
            key = str(item["title"]).lower().strip()
            text = f"{item['title']} {item['summary']}".lower()
            if key in seen_titles:
                continue
            if not any(keyword.lower() in text for keyword in AGRICULTURE_KEYWORDS):
                continue
            seen_titles.add(key)
            merged.append(item)

    merged.sort(key=_published_timestamp, reverse=True)
    if len(merged) < 6:
        for batch in batches:
            for item in batch:
                key = str(item["title"]).lower().strip()
                if key in seen_titles:
                    continue
                seen_titles.add(key)
                merged.append(item)
    merged.sort(key=_published_timestamp, reverse=True)
    return merged[:limit]
