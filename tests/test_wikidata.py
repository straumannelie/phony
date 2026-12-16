import json
from collections.abc import Mapping
from pathlib import Path
from typing import Any

import pytest

from phony_data.musicbrainz.client import Response
from phony_data.wikidata import (
    NamesMissingError,
    fetch_names,
    load_name_entities,
    name_batches,
    name_variants,
    names_url,
    transliterate,
)


def _names(language: str, *values: str) -> list[dict[str, str]]:
    return [{"language": language, "value": v} for v in values]


TCHAIKOVSKY: dict[str, Any] = {
    "id": "Q7315",
    "labels": {
        lang: {"language": lang, "value": value}
        for lang, value in {
            "en": "Pyotr Ilyich Tchaikovsky",
            "fr": "Piotr Ilitch Tchaïkovski",
            "it": "Pëtr Il'ič Čajkovskij",
            "de": "Pjotr Iljitsch Tschaikowski",
            "ru": "Пётр Ильич Чайковский",
        }.items()
    },
    "aliases": {
        "en": _names("en", "Chajkovskij", "Piotr Ilyitch Tchaikovsky"),
        "ru": _names("ru", "Чайковский", "Чайковский Пётр Ильич"),
        "it": _names("it", "Pyotr Ilyich Tchaikovsky", "Petr Cajkovskij"),
        "de": _names("de", "Pëtr Ilʹič Čajkovskij", "Pjotr Tschaikowski"),
        "fr": _names("fr", "Piotr Tchaïkovsky", "Piotr Ilitch Tchaïkovsky"),
    },
}


def test_russian_names_are_transliterated_for_search() -> None:
    assert transliterate("Пётр Ильич Чайковский") == "pyotr ilyich chaykovsky"
    assert transliterate("Сергей Сергеевич Прокофьев") == "sergey sergeyevich prokofyev"
    assert transliterate("Римский-Корсаков, Николай") == "rimsky-korsakov, nikolay"
    assert transliterate("Хачатурян") == "khachaturyan"
    assert transliterate("Igor Stravinsky") == "Igor Stravinsky"


def test_variants_keep_four_languages_and_transliterated_russian_once() -> None:
    variants = name_variants(TCHAIKOVSKY)
    assert variants[:3] == ["Pyotr Ilyich Tchaikovsky", "Chajkovskij", "Piotr Ilyitch Tchaikovsky"]
    assert variants.count("Pyotr Ilyich Tchaikovsky") == 1
    assert "Pjotr Tschaikowski" in variants
    assert variants[-3:] == ["pyotr ilyich chaykovsky", "chaykovsky", "chaykovsky pyotr ilyich"]
    assert name_variants({}) == []


def test_names_are_fetched_once_per_batch_and_read_from_the_cache(tmp_path: Path) -> None:
    ids = [f"Q{n}" for n in range(1, 61)] + ["Q7315"]
    assert [len(b) for b in name_batches(ids)] == [50, 11]
    urls: list[str] = []

    def transport(url: str, headers: Mapping[str, str]) -> Response:
        urls.append(url)
        assert "contact@example.org" in headers["User-Agent"]
        return Response(200, {}, json.dumps({"entities": {"Q7315": TCHAIKOVSKY}}).encode())

    with pytest.raises(NamesMissingError):
        load_name_entities(tmp_path, ids)
    assert fetch_names(tmp_path, ids, "contact@example.org", transport, sleep=lambda _: None) == 2
    assert fetch_names(tmp_path, ids, "contact@example.org", transport, sleep=lambda _: None) == 0
    assert urls == [names_url(b) for b in name_batches(ids)]
    assert "languages=en%7Cfr%7Cde%7Cit%7Cru" in urls[0]
    assert name_variants(load_name_entities(tmp_path, ids)["Q7315"])[0] == "Pyotr Ilyich Tchaikovsky"


def test_a_failed_request_is_not_cached(tmp_path: Path) -> None:
    def transport(url: str, headers: Mapping[str, str]) -> Response:
        return Response(503, {}, b"")

    with pytest.raises(RuntimeError):
        fetch_names(tmp_path, ["Q7315"], "contact@example.org", transport)
    assert not list(tmp_path.iterdir())
