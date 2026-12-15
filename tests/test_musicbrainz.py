import gzip
import json
from pathlib import Path
from typing import Any

import pytest

from phony_data.catalogue import Registry
from phony_data.composers import ComposerIdentity
from phony_data.musicbrainz.cache import BASE_INCLUDES, RICH_INCLUDES, load_best, load_cached, new_page_path
from phony_data.musicbrainz.classify import classify_catalogue, parse_musicbrainz_key
from phony_data.musicbrainz.stage import classify_composer
from phony_data.paths import Paths

REPO = Path(__file__).resolve().parent.parent
MOZART = "196"
ELGAR = "198"


def _classified(sample: dict[str, Any], registry: Registry, composer_id: str) -> dict[str, dict[str, Any]]:
    works = {w["id"]: w for w in sample["works"][composer_id]}
    records = classify_catalogue(works, sample["artists"][composer_id], composer_id, registry)
    return {r["id"]: r for r in records}


def _record(sample: dict[str, Any], registry: Registry, composer_id: str, label: str) -> dict[str, Any]:
    return _classified(sample, registry, composer_id)[sample["labels"][label]]


@pytest.mark.parametrize(
    ("composer_id", "label", "expected"),
    [
        (MOZART, "requiem_original", ("work", None, False)),
        (MOZART, "requiem_completion", ("version", None, True)),
        (MOZART, "k466", ("work", None, False)),
        (MOZART, "movement", ("part", "movement", False)),
        (MOZART, "multi_parent", ("part", "act", False)),
        (MOZART, "orphan_horn", ("part", "movement", False)),
        (MOZART, "collection", ("collection", None, False)),
        (MOZART, "quartet_k80_first", ("work", None, False)),
        (MOZART, "quartet_k80_final", ("version", None, False)),
        (MOZART, "arrangement_alkan", ("arrangement", None, True)),
        (MOZART, "missing_parent", ("arrangement", None, True)),
        (MOZART, "catch_all", ("noise", None, None)),
        (MOZART, "previous_attribution", ("noise", None, True)),
        (MOZART, "pop_song", ("noise", None, None)),
        (MOZART, "entfuhrung_canonical", ("work", None, False)),
        (MOZART, "arrangement_parent", ("work", None, False)),
        (MOZART, "arranged_original", ("arrangement", None, False)),
        (MOZART, "k388_canonical", ("work", None, False)),
        (MOZART, "k388_quintet", ("arrangement", None, False)),
        (MOZART, "went_arrangement", ("arrangement", None, True)),
        (MOZART, "own_arrangement_k41", ("arrangement", None, False)),
        (MOZART, "variations_with_theme_author", ("work", None, False)),
        (MOZART, "variations_external_link", ("work", None, False)),
        (MOZART, "completion_in_title", ("version", None, True)),
        (MOZART, "orphan_roman_end", ("part", "movement", False)),
        (MOZART, "reference_in_disambiguation", ("work", None, False)),
        (ELGAR, "based_on_own_work", ("work", None, False)),
        (ELGAR, "co_composed_film", ("noise", None, True)),
        (ELGAR, "elgar_cello", ("work", None, False)),
        (ELGAR, "elgar_self_arrangement", ("arrangement", None, False)),
    ],
)
def test_classification_of_real_entities(
    registry: Registry,
    musicbrainz_sample: dict[str, Any],
    composer_id: str,
    label: str,
    expected: tuple[str, str | None, bool | None],
) -> None:
    record = _record(musicbrainz_sample, registry, composer_id, label)
    assert (record["class"], record["part_type"], record["other_hand"]) == expected


def test_completion_points_to_the_original(registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "requiem_completion")
    assert f"revision_of:{musicbrainz_sample['labels']['requiem_original']}" in record["evidence"]
    assert "co_composer:Michael Finnissy" in record["evidence"]


def test_derivation_link_to_a_catch_all_is_not_evidence(registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "entfuhrung_canonical")
    assert record["evidence"] == ["top_level_composer_credit"]
    assert "arrangement:backward:fd397e81-e9f6-4e8c-8bdd-d7af964c9488" in record["related"]


def test_reference_from_disambiguation_when_title_has_none(
    registry: Registry, musicbrainz_sample: dict[str, Any]
) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "reference_in_disambiguation")
    assert record["reference_source"] == "disambiguation"
    assert [r["number"] for r in record["catalogue_references"]] == ["34"]


def test_kochel_numbers_joined_by_plus_are_alternates(registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "kochel_plus")
    assert [(r["number"], r["alternates"]) for r in record["catalogue_references"]] == [("208", ["102"])]


def test_co_composers_are_listed(registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "variations_with_theme_author")
    assert record["co_composers"] == ["Christian Ernst Graf"]


def test_original_keeps_its_source_metadata(registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "requiem_original")
    assert record["key"] == {"tonic": "D", "mode": "minor", "raw": "D minor"}
    assert record["composition"] == {"begin": "1791-09-15", "end": "1791-11-20"}
    assert record["fragment"] is True
    assert [r["number"] for r in record["catalogue_references"]] == ["626"]


def test_title_references_take_precedence_over_aliases(registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "movement")
    assert record["reference_source"] == "title"
    assert [(r["system"], r["number"]) for r in record["catalogue_references"]] == [("kochel", "466")]


def test_parenthetical_reference_to_another_work_is_ignored(
    registry: Registry, musicbrainz_sample: dict[str, Any]
) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "based_on_cadenza")
    assert [r["number"] for r in record["catalogue_references"]] == ["626aI", "624"]


def test_children_inherit_excluding_ancestors(registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    classified = _classified(musicbrainz_sample, registry, MOZART)
    labels = musicbrainz_sample["labels"]
    child = classified[labels["child_of_went"]]
    assert (child["class"], child["depth"], child["inherited_flags"]) == ("arrangement", 1, ["ancestor_arrangement"])
    shared = classified[labels["child_of_version_and_work"]]
    assert {p["id"] for p in shared["parents"]} == {labels["version_parent"], labels["work_parent"]}
    assert shared["inherited_flags"] == ["ancestor_version_by_other_hand"]


def test_parents_outside_the_catalogue_are_flagged(registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "multi_parent")
    assert len(record["parents"]) == 4
    assert not any(p["in_catalogue"] for p in record["parents"])
    assert record["depth"] == 0


def test_children_follow_the_ordering_key(registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    record = _record(musicbrainz_sample, registry, MOZART, "k466")
    keys = [c["ordering_key"] for c in record["children"]]
    assert keys == sorted(keys)
    assert len(keys) == 3


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("D minor", {"tonic": "D", "mode": "minor", "raw": "D minor"}),
        ("B-flat major", {"tonic": "B-flat", "mode": "major", "raw": "B-flat major"}),
        ("F-sharp", {"tonic": "F-sharp", "mode": None, "raw": "F-sharp"}),
        ("D dorian", {"tonic": "D", "mode": None, "raw": "D dorian"}),
        ("atonal", {"tonic": None, "mode": None, "raw": "atonal"}),
        (None, None),
    ],
)
def test_musicbrainz_key(value: str | None, expected: dict[str, str | None] | None) -> None:
    assert parse_musicbrainz_key(value) == expected


def _write_legacy_page(paths: Paths, artist_id: str, offset: int, count: int, works: list[dict[str, Any]]) -> None:
    directory = paths.legacy_musicbrainz_pages / artist_id
    directory.mkdir(parents=True, exist_ok=True)
    page = {"work-count": count, "work-offset": offset, "works": works}
    (directory / f"{offset:07d}.json").write_text(json.dumps(page), encoding="utf-8")


def test_cache_completeness(tmp_path: Path, musicbrainz_sample: dict[str, Any]) -> None:
    paths = Paths(tmp_path)
    artist = musicbrainz_sample["artists"][MOZART]
    works = musicbrainz_sample["works"][MOZART]
    assert load_cached(paths, artist) is None
    _write_legacy_page(paths, artist, 0, len(works) + 100, works)
    partial = load_cached(paths, artist)
    assert partial is not None
    assert not partial.complete
    _write_legacy_page(paths, artist, 0, len(works), works)
    full = load_cached(paths, artist)
    assert full is not None
    assert full.complete
    assert set(full.works) == {w["id"] for w in works}


def test_new_cache_takes_precedence_over_legacy(tmp_path: Path, musicbrainz_sample: dict[str, Any]) -> None:
    paths = Paths(tmp_path)
    artist = musicbrainz_sample["artists"][ELGAR]
    works = musicbrainz_sample["works"][ELGAR]
    _write_legacy_page(paths, artist, 0, 1, works[:1])
    target = new_page_path(paths, BASE_INCLUDES, artist, 0)
    target.parent.mkdir(parents=True)

    page = {"work-count": len(works), "work-offset": 0, "works": works}
    target.write_bytes(gzip.compress(json.dumps(page).encode()))
    cached = load_cached(paths, artist)
    assert cached is not None
    assert (cached.work_count, cached.complete) == (len(works), True)


def _write_page(paths: Paths, includes: tuple[str, ...], artist: str, count: int, works: list[dict[str, Any]]) -> None:
    target = new_page_path(paths, includes, artist, 0)
    target.parent.mkdir(parents=True, exist_ok=True)
    page = {"work-count": count, "work-offset": 0, "works": works}
    target.write_bytes(gzip.compress(json.dumps(page).encode()))


def test_best_cache_prefers_a_complete_rich_download(tmp_path: Path, musicbrainz_sample: dict[str, Any]) -> None:
    paths = Paths(tmp_path)
    artist = musicbrainz_sample["artists"][ELGAR]
    works = musicbrainz_sample["works"][ELGAR]
    _write_page(paths, BASE_INCLUDES, artist, len(works), works)
    _write_page(paths, RICH_INCLUDES, artist, len(works) + 1, works)
    partial = load_best(paths, artist)
    assert partial is not None
    assert partial.includes == BASE_INCLUDES
    _write_page(paths, RICH_INCLUDES, artist, len(works), works)
    rich = load_best(paths, artist)
    assert rich is not None
    assert rich.includes == RICH_INCLUDES


def _stage_workspace(tmp_path: Path) -> Paths:
    (tmp_path / "config").mkdir()
    source = REPO / "config" / "catalogue_systems.toml"
    (tmp_path / "config" / "catalogue_systems.toml").write_text(source.read_text(encoding="utf-8"), encoding="utf-8")
    return Paths(tmp_path)


def test_stage_writes_once_then_skips(tmp_path: Path, registry: Registry, musicbrainz_sample: dict[str, Any]) -> None:
    paths = _stage_workspace(tmp_path)
    artist = musicbrainz_sample["artists"][ELGAR]
    identity = ComposerIdentity(ELGAR, "Edward Elgar", "Romantic", (artist,))
    assert classify_composer(paths, registry, identity).status == "no_cache"
    works = musicbrainz_sample["works"][ELGAR]
    _write_legacy_page(paths, artist, 0, len(works), works)
    first = classify_composer(paths, registry, identity)
    assert first.status == "written"
    assert first.summary is not None
    assert first.summary["classes"] == {"arrangement": 1, "noise": 1, "work": 3}
    output = paths.stage("musicbrainz") / "classified" / f"{ELGAR}.json"
    written = output.read_bytes()
    assert classify_composer(paths, registry, identity).status == "unchanged"
    assert classify_composer(paths, registry, identity, force=True).status == "written"
    assert output.read_bytes() == written
