from collections.abc import Iterable, Mapping
from datetime import UTC, datetime
from typing import Any

from phony_data.musicbrainz.client import THROTTLED


def _window_start(moment: datetime, minutes: int) -> datetime:
    total = moment.hour * 60 + moment.minute
    start = total - total % minutes
    return moment.replace(hour=start // 60, minute=start % 60, second=0, microsecond=0)


def windows(records: Iterable[Mapping[str, Any]], minutes: int, since: datetime | None = None) -> list[dict[str, Any]]:
    if since is not None and since.tzinfo is None:
        since = since.replace(tzinfo=UTC)
    grouped: dict[datetime, list[Mapping[str, Any]]] = {}
    for record in records:
        moment = datetime.fromisoformat(str(record["at"]))
        if since is None or moment >= since:
            grouped.setdefault(_window_start(moment, minutes), []).append(record)
    rows = []
    for start, items in sorted(grouped.items()):
        throttled = sum(1 for r in items if r["status"] in THROTTLED)
        intervals = [float(r["interval_s"]) for r in items if r.get("interval_s") is not None]
        rows.append(
            {
                "window_start": start.isoformat(timespec="minutes"),
                "requests": len(items),
                "ok": sum(1 for r in items if r["status"] == 200),
                "throttled": throttled,
                "throttled_rate": round(throttled / len(items), 3),
                "interval_max_s": max(intervals) if intervals else None,
            }
        )
    return rows
