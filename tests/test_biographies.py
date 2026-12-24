import json
from pathlib import Path
from typing import Any

import pytest

from phony_data.export.biographies import without_orphaned_punctuation
from phony_data.export.build import biography
from phony_data.export.check import CheckResult, check_biography

FIXTURES = Path(__file__).resolve().parent / "fixtures"


@pytest.fixture(scope="module")
def sources() -> dict[str, dict[str, Any]]:
    data = json.loads((FIXTURES / "biographies_sample.json").read_text(encoding="utf-8"))
    return {c["name"]: c for c in data["composers"]}


@pytest.mark.parametrize(
    ("name", "opening", "cleaned"),
    [
        ("Elgar", "1st Baronet ( ; 2 June 1857", "1st Baronet (2 June 1857"),
        ("Purcell", "Henry Purcell (, rare: ; c.", "Henry Purcell (rare: ; c."),
    ],
)
def test_punctuation_orphaned_at_the_start_of_a_parenthesis_is_removed(
    sources: dict[str, dict[str, Any]], name: str, opening: str, cleaned: str
) -> None:
    source = sources[name]
    exported = biography(source)
    assert exported is not None
    assert opening in source["biography"]
    assert exported["text"] == source["biography"].replace(opening, cleaned)
    assert exported["modified"] is True
    assert exported["revision_url"] == source["wikipedia"]["revision_url"]


def test_a_biography_without_orphaned_punctuation_is_unchanged(sources: dict[str, dict[str, Any]]) -> None:
    gorecki = sources["Górecki"]
    exported = biography(gorecki)
    assert exported is not None
    assert exported["text"] == gorecki["biography"]
    assert exported["modified"] is False


def test_the_check_refuses_orphaned_punctuation(sources: dict[str, dict[str, Any]]) -> None:
    elgar = sources["Elgar"]
    result = CheckResult()
    check_biography({**elgar, "biography": {"text": elgar["biography"]}}, result)
    assert list(result.errors) == ["biography_orphaned_punctuation"]
    result = CheckResult()
    check_biography({**elgar, "biography": {"text": without_orphaned_punctuation(elgar["biography"])}}, result)
    check_biography({**elgar, "biography": None}, result)
    assert not result.errors
