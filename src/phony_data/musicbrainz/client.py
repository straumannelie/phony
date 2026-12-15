import json
import os
import time
import urllib.error
import urllib.parse
import urllib.request
from collections.abc import Callable, Mapping
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path
from typing import Any, Protocol

from phony_data import __version__

API = "https://musicbrainz.org/ws/2"
MIN_INTERVAL = 1.2
MAX_INTERVAL = 2.0
INTERVAL_STEP = 0.5
THROTTLED = frozenset({429, 503})
REASON_LENGTH = 160
MAX_ATTEMPTS = 8
MAX_BACKOFF = 120.0
BASE_BACKOFF = 2.0
TIMEOUT = 60.0
RETRYABLE = frozenset({429, 500, 502, 503, 504})


class ContactMissingError(RuntimeError):
    pass


class RequestFailedError(RuntimeError):
    pass


def load_contact(root: Path, environ: Mapping[str, str] = os.environ) -> str:
    value = environ.get("PHONY_CONTACT", "").strip()
    env_file = root / ".env"
    if not value and env_file.is_file():
        for line in env_file.read_text(encoding="utf-8").splitlines():
            name, _, raw = line.partition("=")
            if name.strip() == "PHONY_CONTACT":
                value = raw.strip().strip("\"'")
    if not value or any(c in value for c in "\r\n()"):
        raise ContactMissingError("Set PHONY_CONTACT in the environment or in the ignored .env file")
    return value


def user_agent(contact: str) -> str:
    return f"Phony/{__version__} ( {contact} )"


@dataclass(frozen=True, slots=True)
class Response:
    status: int
    headers: Mapping[str, str]
    body: bytes


class Transport(Protocol):
    def __call__(self, url: str, headers: Mapping[str, str]) -> Response: ...


def urllib_transport(url: str, headers: Mapping[str, str]) -> Response:
    request = urllib.request.Request(url, headers=dict(headers))
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as reply:
            return Response(reply.status, dict(reply.headers.items()), reply.read())
    except urllib.error.HTTPError as error:
        return Response(error.code, dict(error.headers.items()), error.read())


def browse_url(artist_id: str, includes: tuple[str, ...], offset: int, limit: int) -> str:
    query = urllib.parse.urlencode(
        {"artist": artist_id, "inc": "+".join(includes), "limit": limit, "offset": offset, "fmt": "json"},
        safe="+",
    )
    return f"{API}/work?{query}"


def reason(body: bytes) -> str | None:
    text = " ".join(body.decode("utf-8", errors="replace").split())
    return text[:REASON_LENGTH] or None


def _retry_after(headers: Mapping[str, str]) -> float | None:
    for name, value in headers.items():
        if name.lower() == "retry-after":
            try:
                return max(0.0, float(value))
            except ValueError:
                return None
    return None


@dataclass(slots=True)
class Client:
    contact: str
    log_path: Path
    transport: Transport = urllib_transport
    clock: Callable[[], float] = time.monotonic
    sleep: Callable[[float], None] = time.sleep
    min_interval: float = MIN_INTERVAL
    max_interval: float = MAX_INTERVAL
    requests: int = 0
    _last: float | None = field(default=None, repr=False)

    def _wait(self) -> None:
        if self._last is not None:
            remaining = self.min_interval - (self.clock() - self._last)
            if remaining > 0:
                self.sleep(remaining)

    def _log(self, record: dict[str, Any]) -> None:
        self.log_path.parent.mkdir(parents=True, exist_ok=True)
        with self.log_path.open("a", encoding="utf-8") as handle:
            handle.write(json.dumps(record, ensure_ascii=False) + "\n")

    def get_json(self, url: str) -> dict[str, Any]:
        result: dict[str, Any] = json.loads(self.get_bytes(url))
        return result

    def get_bytes(self, url: str) -> bytes:
        headers = {"User-Agent": user_agent(self.contact), "Accept": "application/json"}
        for attempt in range(1, MAX_ATTEMPTS + 1):
            self._wait()
            started = self.clock()
            response: Response | None = None
            error: str | None = None
            try:
                response = self.transport(url, headers)
            except (urllib.error.URLError, TimeoutError, ConnectionError) as failure:
                error = type(failure).__name__
            self._last = self.clock()
            self.requests += 1
            status = response.status if response else None
            if response is not None and response.status == 200:
                self._log(self._record(url, attempt, status, None, started=started, backoff=None))
                return response.body
            if response is not None and response.status not in RETRYABLE:
                self._log(self._record(url, attempt, status, None, started=started, backoff=None))
                raise RequestFailedError(f"MusicBrainz answered {response.status} for {url}")
            if response is not None and response.status in THROTTLED:
                self.min_interval = min(self.max_interval, self.min_interval + INTERVAL_STEP)
            delay = _retry_after(response.headers) if response else None
            backoff = min(MAX_BACKOFF, max(delay or 0.0, BASE_BACKOFF * 2 ** (attempt - 1)))
            detail = error or (reason(response.body) if response else None)
            self._log(self._record(url, attempt, status, detail, started=started, backoff=backoff))
            if attempt < MAX_ATTEMPTS:
                self.sleep(backoff)
        raise RequestFailedError(f"MusicBrainz request failed after {MAX_ATTEMPTS} attempts: {url}")

    def _record(
        self, url: str, attempt: int, status: int | None, error: str | None, *, started: float, backoff: float | None
    ) -> dict[str, Any]:
        return {
            "at": datetime.now(UTC).isoformat(timespec="seconds"),
            "url": url,
            "attempt": attempt,
            "status": status,
            "error": error,
            "duration_ms": round((self.clock() - started) * 1000),
            "backoff_s": backoff,
            "interval_s": self.min_interval,
        }
