"""Opt-in web lookup. Providers receive only a short query."""

import re
from dataclasses import dataclass, field
from typing import Protocol
from urllib.parse import urlsplit

from ..config import Config
from ..providers._http import post_json
from ..redact import redact

TIMEOUT = 8.0
_EMAIL = re.compile(r"[^\s@]+@[^\s@]+\.[^\s@]+")


@dataclass(frozen=True)
class SearchHit:
    title: str
    url: str
    snippet: str


class SearchBackend(Protocol):
    name: str

    async def search(self, query: str, limit: int = 5) -> list[SearchHit]: ...


def clean_query(query: str) -> str:
    query = " ".join(query.split())
    if not 1 <= len(query) <= 200 or not query.isprintable():
        raise ValueError("search refused: use a printable phrase of 1 to 200 characters")
    if redact(query) != query or _EMAIL.search(query):
        raise ValueError("search refused: use a general phrase without credentials or email addresses")
    return query


def _clean_field(value: object, limit: int) -> str:
    return " ".join(redact(value).split())[:limit] if isinstance(value, str) else ""


def _safe_url(value: object) -> str | None:
    if not isinstance(value, str) or not 1 <= len(value) <= 2048 or any(c.isspace() for c in value):
        return None
    try:
        url = urlsplit(value)
        if url.scheme in ("http", "https") and url.hostname and url.username is None and redact(value) == value:
            return value
    except ValueError:
        pass
    return None


@dataclass(frozen=True)
class _Backend:
    name: str
    key: str = field(repr=False)

    async def search(self, query: str, limit: int = 5) -> list[SearchHit]:
        query = clean_query(query)
        if self.name == "exa":
            data = await post_json(
                "https://api.exa.ai/search",
                headers={"x-api-key": self.key},
                payload={"query": query, "numResults": limit, "contents": {"highlights": True}},
                timeout=TIMEOUT,
            )
        else:
            data = await post_json(
                "https://api.search.brave.com/res/v1/web/search",
                headers={"X-Subscription-Token": self.key},
                payload={"q": query, "count": limit, "text_decorations": False},
                timeout=TIMEOUT,
            )
            data = data.get("web", {})
        rows = data.get("results", [])
        hits = []
        for row in rows:
            if not isinstance(row, dict) or not (url := _safe_url(row.get("url"))):
                continue
            snippet = row.get("description")
            if self.name == "exa":
                highlights = row.get("highlights")
                snippet = " ".join(h for h in highlights if isinstance(h, str)) if isinstance(highlights, list) else ""
            hits.append(SearchHit(_clean_field(row.get("title"), 160), url, _clean_field(snippet, 500)))
            if len(hits) >= limit:
                break
        return hits


def get_search(spec: str, config: Config) -> SearchBackend | None:
    if spec in ("exa", "brave") and (key := config.api_key(spec)):
        return _Backend(spec, key)
    return None
