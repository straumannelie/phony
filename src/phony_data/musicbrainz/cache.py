from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from phony_data.jsonio import read_json
from phony_data.paths import Paths

BASE_INCLUDES: tuple[str, ...] = ("aliases", "artist-rels", "work-rels")
RICH_INCLUDES: tuple[str, ...] = (*BASE_INCLUDES, "series-rels", "url-rels")


def include_signature(includes: tuple[str, ...]) -> str:
    return "+".join(includes)


def signature_directory(includes: tuple[str, ...]) -> str:
    return ".".join(includes)


@dataclass(frozen=True, slots=True)
class Page:
    offset: int
    work_count: int
    works: list[dict[str, Any]]
    path: Path


def new_page_path(paths: Paths, includes: tuple[str, ...], artist_id: str, offset: int) -> Path:
    return paths.musicbrainz_cache / signature_directory(includes) / artist_id / f"{offset:07d}.json.gz"


def manifest_path(paths: Paths, includes: tuple[str, ...], artist_id: str) -> Path:
    return paths.stage("musicbrainz") / "manifests" / signature_directory(includes) / f"{artist_id}.json"


def _legacy_pages(paths: Paths, artist_id: str) -> list[Path]:
    directory = paths.legacy_musicbrainz_pages / artist_id
    return sorted(directory.glob("*.json")) if directory.is_dir() else []


def _new_pages(paths: Paths, includes: tuple[str, ...], artist_id: str) -> list[Path]:
    directory = paths.musicbrainz_cache / signature_directory(includes) / artist_id
    return sorted(directory.glob("*.json.gz")) if directory.is_dir() else []


def page_files(paths: Paths, artist_id: str, includes: tuple[str, ...] = BASE_INCLUDES) -> list[Path]:
    new = _new_pages(paths, includes, artist_id)
    if new:
        return new
    return _legacy_pages(paths, artist_id) if includes == BASE_INCLUDES else []


def read_pages(files: list[Path]) -> Iterator[Page]:
    for path in files:
        data = read_json(path)
        works, count, offset = data.get("works"), data.get("work-count"), data.get("work-offset")
        if not isinstance(works, list) or not isinstance(count, int) or not isinstance(offset, int):
            raise ValueError(f"Malformed MusicBrainz page {path}")
        yield Page(offset, count, works, path)


@dataclass(frozen=True, slots=True)
class CachedCatalogue:
    artist_id: str
    includes: tuple[str, ...]
    works: dict[str, dict[str, Any]]
    work_count: int
    pages: int
    complete: bool


def load_cached(paths: Paths, artist_id: str, includes: tuple[str, ...] = BASE_INCLUDES) -> CachedCatalogue | None:
    files = page_files(paths, artist_id, includes)
    if not files:
        return None
    works: dict[str, dict[str, Any]] = {}
    counts: set[int] = set()
    pages = list(read_pages(files))
    for page in pages:
        counts.add(page.work_count)
        for work in page.works:
            works[work["id"]] = work
    work_count = max(counts)
    offsets = sorted(p.offset for p in pages)
    complete = len(counts) == 1 and offsets[0] == 0 and len(set(offsets)) == len(offsets) and len(works) == work_count
    return CachedCatalogue(artist_id, includes, works, work_count, len(pages), complete)


def load_best(paths: Paths, artist_id: str) -> CachedCatalogue | None:
    found = [load_cached(paths, artist_id, includes) for includes in (RICH_INCLUDES, BASE_INCLUDES)]
    present = [c for c in found if c is not None]
    return next((c for c in present if c.complete), present[0] if present else None)
