from typing import Any

from phony_data.export.lifespan import death_year

GREGORIAN = "http://www.wikidata.org/entity/Q1985727"
BIRTWISTLE = {
    "id": "48",
    "death_year": None,
    "death_dates": [{"year": 2022, "month": 4, "day": 18, "precision": 11, "calendar": GREGORIAN}],
}
PART: dict[str, Any] = {"id": "5", "death_year": None, "death_dates": []}
OCKEGHEM = {
    "id": "117",
    "death_year": 1496,
    "death_dates": [
        {"year": 1497, "month": 2, "day": 6, "precision": 11, "calendar": "http://www.wikidata.org/entity/Q1985786"}
    ],
}
GUARNIERI_DATES = [
    {"year": 1993, "month": 1, "day": 13, "precision": 11, "calendar": GREGORIAN},
    {"year": 1933, "month": 1, "day": 13, "precision": 11, "calendar": GREGORIAN},
]


def test_wikidata_gives_the_death_year_open_opus_lacks() -> None:
    assert death_year(BIRTWISTLE) == 2022


def test_a_living_composer_keeps_a_null_death_year() -> None:
    assert death_year(PART) is None


def test_the_open_opus_year_is_kept_when_present() -> None:
    assert death_year(OCKEGHEM) == 1496


def test_conflicting_wikidata_years_give_no_year() -> None:
    assert death_year({"id": "159", "death_year": None, "death_dates": GUARNIERI_DATES}) is None


def test_a_date_known_only_to_the_decade_gives_no_year() -> None:
    decade = [{"year": 2020, "month": 0, "day": 0, "precision": 8, "calendar": GREGORIAN}]
    assert death_year({"id": "48", "death_year": None, "death_dates": decade}) is None
