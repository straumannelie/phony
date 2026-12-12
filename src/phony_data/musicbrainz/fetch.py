import gzip
import json
import math
from dataclasses import dataclass
from datetime import UTC, datetime
from typing import Any, Literal

from phony_data import __version__
from phony_data.jsonio import read_json, write_bytes_atomic, write_json
from phony_data.musicbrainz.cache import (
    include_signature,
    load_cached,
    manifest_path,
    new_page_path,
    signature_directory,
)
from phony_data.musicbrainz.client import Client, browse_url
from phony_data.paths import Paths

PAGE_SIZE = 100

type FetchStatus = Literal["complete", "incomplete", "inconsistent"]


@dataclass(frozen=True, slots=True)
class Sizing:
    artist_id: str
    includes: tuple[str, ...]
    work_count: int

    @property
    def pages(self) -> int:
        return math.ceil(self.work_count / PAGE_SIZE)


def _work_count(page: dict[str, Any]) -> int:
    count = page.get("work-count")
    if not isinstance(count, int) or isinstance(count, bool):
        raise ValueError("MusicBrainz page without an integer work-count")
    return count


def size(client: Client, artist_id: str, includes: tuple[str, ...]) -> Sizing:
    page = client.get_json(browse_url(artist_id, includes, 0, 1))
    return Sizing(artist_id, includes, _work_count(page))


@dataclass(frozen=True, slots=True)
class FetchResult:
    artist_id: str
    includes: tuple[str, ...]
    status: FetchStatus
    work_count: int
    distinct_works: int
    pages_written: int
    pages_present: int
    requests: int


def _page(
    client: Client, paths: Paths, artist_id: str, includes: tuple[str, ...], *, offset: int, page_size: int
) -> tuple[dict[str, Any], bool]:
    target = new_page_path(paths, includes, artist_id, offset)
    if target.exists():
        existing: dict[str, Any] = read_json(target)
        return existing, False
    body = client.get_bytes(browse_url(artist_id, includes, offset, page_size))
    page: dict[str, Any] = json.loads(body)
    write_bytes_atomic(target, gzip.compress(body, mtime=0))
    return page, True


def fetch_catalogue(
    client: Client, paths: Paths, artist_id: str, includes: tuple[str, ...], page_size: int = PAGE_SIZE
) -> FetchResult:
    requests_before = client.requests
    first, written = _page(client, paths, artist_id, includes, offset=0, page_size=page_size)
    count = _work_count(first)
    pages_written = int(written)
    status: FetchStatus = "complete"
    step = max(len(first.get("works") or []), 1) if not written else page_size
    for offset in range(step, count, step):
        page, written = _page(client, paths, artist_id, includes, offset=offset, page_size=page_size)
        pages_written += int(written)
        if _work_count(page) != count:
            status = "inconsistent"
            break
    cached = load_cached(paths, artist_id, includes)
    distinct = len(cached.works) if cached else 0
    if status == "complete" and not (cached and cached.complete):
        status = "incomplete"
    result = FetchResult(
        artist_id=artist_id,
        includes=includes,
        status=status,
        work_count=count,
        distinct_works=distinct,
        pages_written=pages_written,
        pages_present=cached.pages if cached else 0,
        requests=client.requests - requests_before,
    )
    write_json(
        manifest_path(paths, includes, artist_id),
        {
            "artist_id": artist_id,
            "includes": include_signature(includes),
            "directory": signature_directory(includes),
            "status": result.status,
            "work_count": result.work_count,
            "distinct_works": result.distinct_works,
            "pages_present": result.pages_present,
            "pages_written_last_run": result.pages_written,
            "requests_last_run": result.requests,
            "checked_at": datetime.now(UTC).isoformat(timespec="seconds"),
            "client": f"Phony/{__version__}",
        },
    )
    return result
