from collections.abc import Mapping
from typing import Any

YEAR_PRECISION = 9


def death_year(record: Mapping[str, Any]) -> int | None:
    recorded = record.get("death_year")
    if isinstance(recorded, int):
        return recorded
    years = {
        date["year"]
        for date in record.get("death_dates") or []
        if isinstance(date.get("year"), int) and date.get("precision", 0) >= YEAR_PRECISION
    }
    return years.pop() if len(years) == 1 else None
