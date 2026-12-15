import json
import urllib.parse
from collections.abc import Mapping
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Any

import pytest

from phony_data.jsonio import read_json
from phony_data.musicbrainz.cache import BASE_INCLUDES, load_cached, manifest_path, new_page_path
from phony_data.musicbrainz.client import (
    Client,
    ContactMissingError,
    RequestFailedError,
    Response,
    browse_url,
    load_contact,
    user_agent,
)
from phony_data.musicbrainz.fetch import fetch_catalogue, size
from phony_data.musicbrainz.traffic import windows
from phony_data.paths import Paths

CONTACT = "phony-tests@example.org"


@dataclass(slots=True)
class FakeTime:
    now: float = 1000.0
    sleeps: list[float] = field(default_factory=list)

    def clock(self) -> float:
        return self.now

    def sleep(self, seconds: float) -> None:
        self.sleeps.append(round(seconds, 3))
        self.now += seconds


@dataclass(slots=True)
class FakeMusicBrainz:
    works: list[dict[str, Any]]
    time: FakeTime
    count_override: dict[int, int] = field(default_factory=dict)
    failures: list[Response] = field(default_factory=list)
    calls: list[tuple[str, dict[str, str]]] = field(default_factory=list)

    def __call__(self, url: str, headers: Mapping[str, str]) -> Response:
        self.calls.append((url, dict(headers)))
        self.time.now += 0.3
        if self.failures:
            return self.failures.pop(0)
        query = urllib.parse.parse_qs(urllib.parse.urlparse(url).query)
        offset, limit = int(query["offset"][0]), int(query["limit"][0])
        count = self.count_override.get(offset, len(self.works))
        page = {"work-count": count, "work-offset": offset, "works": self.works[offset : offset + limit]}
        return Response(200, {"Content-Type": "application/json"}, json.dumps(page).encode())


def _client(tmp_path: Path, server: FakeMusicBrainz) -> Client:
    return Client(
        CONTACT, tmp_path / "requests.jsonl", transport=server, clock=server.time.clock, sleep=server.time.sleep
    )


@pytest.fixture
def mozart_works(musicbrainz_sample: dict[str, Any]) -> list[dict[str, Any]]:
    works: list[dict[str, Any]] = musicbrainz_sample["works"]["196"]
    return works


def test_contact_comes_from_environment_or_env_file(tmp_path: Path) -> None:
    assert load_contact(tmp_path, {"PHONY_CONTACT": CONTACT}) == CONTACT
    (tmp_path / ".env").write_text(f"OTHER=1\nPHONY_CONTACT={CONTACT}\n", encoding="utf-8")
    assert load_contact(tmp_path, {}) == CONTACT


def test_missing_contact_stops_before_any_request(tmp_path: Path) -> None:
    with pytest.raises(ContactMissingError):
        load_contact(tmp_path, {})


def test_user_agent_names_the_application_and_contact() -> None:
    assert user_agent(CONTACT) == f"Phony/0.1.0 ( {CONTACT} )"


def test_browse_url_keeps_include_separators() -> None:
    url = browse_url("ae0b2424-d4c5-4c54-82ac-fe3be5453270", BASE_INCLUDES, 0, 1)
    assert url == (
        "https://musicbrainz.org/ws/2/work?artist=ae0b2424-d4c5-4c54-82ac-fe3be5453270"
        "&inc=aliases+artist-rels+work-rels&limit=1&offset=0&fmt=json"
    )


def test_requests_are_spaced_and_logged(tmp_path: Path, mozart_works: list[dict[str, Any]]) -> None:
    server = FakeMusicBrainz(mozart_works, FakeTime())
    client = _client(tmp_path, server)
    client.get_json(browse_url("artist", BASE_INCLUDES, 0, 1))
    client.get_json(browse_url("artist", BASE_INCLUDES, 1, 1))
    assert server.time.sleeps == [1.2]
    assert all(headers["User-Agent"] == user_agent(CONTACT) for _, headers in server.calls)
    log = [json.loads(line) for line in (tmp_path / "requests.jsonl").read_text(encoding="utf-8").splitlines()]
    assert [entry["status"] for entry in log] == [200, 200]
    assert all(CONTACT not in json.dumps(entry) for entry in log)


def test_retry_after_is_honoured(tmp_path: Path, mozart_works: list[dict[str, Any]]) -> None:
    server = FakeMusicBrainz(mozart_works, FakeTime(), failures=[Response(503, {"Retry-After": "7"}, b"")])
    client = _client(tmp_path, server)
    client.get_json(browse_url("artist", BASE_INCLUDES, 0, 1))
    assert 7.0 in server.time.sleeps
    log = [json.loads(line) for line in (tmp_path / "requests.jsonl").read_text(encoding="utf-8").splitlines()]
    assert [(entry["status"], entry["backoff_s"]) for entry in log] == [(503, 7.0), (200, None)]


def test_throttling_widens_the_interval_and_logs_the_reason(tmp_path: Path, mozart_works: list[dict[str, Any]]) -> None:
    busy = Response(503, {"Retry-After": "1"}, b"<html> Your requests are exceeding the allowable rate limit </html>")
    server = FakeMusicBrainz(mozart_works, FakeTime(), failures=[busy, busy])
    client = _client(tmp_path, server)
    client.get_json(browse_url("artist", BASE_INCLUDES, 0, 1))
    assert client.min_interval == pytest.approx(2.0)
    assert server.time.sleeps[:2] == [2.0, 4.0]
    log = [json.loads(line) for line in (tmp_path / "requests.jsonl").read_text(encoding="utf-8").splitlines()]
    assert "allowable rate limit" in log[0]["error"]
    assert [entry["interval_s"] for entry in log] == [1.7, 2.0, 2.0]
    assert windows(log, 5)[0]["throttled"] == 2


def test_interval_never_exceeds_its_ceiling(tmp_path: Path, mozart_works: list[dict[str, Any]]) -> None:
    busy = Response(503, {"Retry-After": "0"}, b"")
    server = FakeMusicBrainz(mozart_works, FakeTime(), failures=[busy] * 5)
    client = _client(tmp_path, server)
    client.get_json(browse_url("artist", BASE_INCLUDES, 0, 1))
    assert client.min_interval == 2.0


def test_client_errors_are_not_retried(tmp_path: Path, mozart_works: list[dict[str, Any]]) -> None:
    server = FakeMusicBrainz(mozart_works, FakeTime(), failures=[Response(404, {}, b"")])
    with pytest.raises(RequestFailedError):
        _client(tmp_path, server).get_json(browse_url("artist", BASE_INCLUDES, 0, 1))
    assert len(server.calls) == 1


def test_sizing_uses_one_request(tmp_path: Path, mozart_works: list[dict[str, Any]]) -> None:
    server = FakeMusicBrainz(mozart_works, FakeTime())
    sizing = size(_client(tmp_path, server), "artist", BASE_INCLUDES)
    assert (sizing.work_count, sizing.pages, len(server.calls)) == (len(mozart_works), 1, 1)


def test_fetch_writes_raw_pages_once_and_resumes(tmp_path: Path, mozart_works: list[dict[str, Any]]) -> None:
    paths = Paths(tmp_path)
    server = FakeMusicBrainz(mozart_works, FakeTime())
    client = _client(tmp_path, server)
    artist = "b972f589-fb0e-474e-b64a-803b0364fa75"
    first = fetch_catalogue(client, paths, artist, BASE_INCLUDES, page_size=10)
    pages = -(-len(mozart_works) // 10)
    assert (first.status, first.pages_written, first.requests) == ("complete", pages, pages)
    stored = new_page_path(paths, BASE_INCLUDES, artist, 10)
    before = stored.read_bytes()
    second = fetch_catalogue(client, paths, artist, BASE_INCLUDES, page_size=10)
    assert (second.status, second.pages_written, second.requests) == ("complete", 0, 0)
    assert stored.read_bytes() == before
    cached = load_cached(paths, artist)
    assert cached is not None
    assert set(cached.works) == {w["id"] for w in mozart_works}
    manifest = read_json(manifest_path(paths, BASE_INCLUDES, artist))
    assert (manifest["status"], manifest["work_count"]) == ("complete", len(mozart_works))


def test_changing_count_stops_the_fetch(tmp_path: Path, mozart_works: list[dict[str, Any]]) -> None:
    paths = Paths(tmp_path)
    server = FakeMusicBrainz(mozart_works, FakeTime(), count_override={10: len(mozart_works) + 1})
    result = fetch_catalogue(_client(tmp_path, server), paths, "artist", BASE_INCLUDES, page_size=10)
    assert (result.status, result.pages_written) == ("inconsistent", 2)


def test_windows_read_a_naive_since_as_utc() -> None:
    log = [
        {"at": "2026-12-15T14:44:59+00:00", "status": 503, "interval_s": 2.0},
        {"at": "2026-12-15T14:48:46+00:00", "status": 200, "interval_s": 2.0},
    ]
    rows = windows(log, 5, datetime.fromisoformat("2026-12-15T14:48"))
    assert [(row["window_start"], row["requests"]) for row in rows] == [("2026-12-15T14:45+00:00", 1)]
