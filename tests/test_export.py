import json
from collections.abc import Mapping
from pathlib import Path
from typing import Any

import pytest

from phony_data.catalogue import CatalogueReference, Registry
from phony_data.export.build import ExportError, apply_field_overrides
from phony_data.export.duplicates import duplicate_redirects
from phony_data.export.enrich import (
    external_links,
    load_series_systems,
    merge_keys,
    movements,
    series_references,
    work_fields,
)
from phony_data.export.links import accepted, decide_links, series_confirmed
from phony_data.export.overrides import Link, OverrideError, Overrides, Unlink, parse_overrides
from phony_data.musicbrainz.classify import classify_catalogue
from phony_data.normalize import normalize_work
from phony_data.openopus import SourceComposer, SourceWork

FIXTURES = Path(__file__).resolve().parent / "fixtures"
REPO = FIXTURES.parent.parent
HANDEL: SourceComposer = {
    "id": "67",
    "name": "Handel",
    "complete_name": "George Frideric Handel",
    "birth": "1685-01-01",
    "death": "1759-01-01",
    "epoch": "Baroque",
    "portrait": "https://assets.openopus.org/portraits/59133744-1568084908.jpg",
}
VIVALDI: SourceComposer = {
    "id": "98",
    "name": "Vivaldi",
    "complete_name": "Antonio Vivaldi",
    "birth": "1678-01-01",
    "death": "1741-01-01",
    "epoch": "Baroque",
    "portrait": "https://assets.openopus.org/portraits/64540242-1568084959.jpg",
}
PACHELBEL: SourceComposer = {
    "id": "115",
    "name": "Pachelbel",
    "complete_name": "Johann Pachelbel",
    "birth": "1653-01-01",
    "death": "1706-01-01",
    "epoch": "Baroque",
    "portrait": "https://assets.openopus.org/portraits/56262073-1568084928.jpg",
}
K550_MAIN = "724cdab2-00ea-4aa2-b2b4-9d246d3672e0"


@pytest.fixture(scope="module")
def mozart_classified(registry: Registry, matching_sample: dict[str, Any]) -> dict[str, dict[str, Any]]:
    raw = {w["id"]: w for w in matching_sample["musicbrainz"]["196"]}
    records = classify_catalogue(raw, matching_sample["artists"]["196"], "196", registry)
    return {r["id"]: r for r in records}


@pytest.fixture(scope="module")
def bach_raw() -> dict[str, dict[str, Any]]:
    data = json.loads((FIXTURES / "export_sample.json").read_text(encoding="utf-8"))
    return {w["id"]: w for w in data["works"]}


def _work(identifier: str, title: str, composer: Mapping[str, Any], genre: str) -> SourceWork:
    return {
        "id": identifier,
        "title": title,
        "subtitle": "",
        "searchterms": "",
        "popular": "0",
        "recommended": "0",
        "genre": genre,
        "composer_id": composer["id"],
    }


def test_overrides_parse_and_validate() -> None:
    parsed = parse_overrides({"unlink": [{"work": "9154", "reason": "Open Opus swaps BWV 668 and 668a"}]})
    assert parsed.unlinks == (Unlink("9154", "Open Opus swaps BWV 668 and 668a"),)
    with pytest.raises(OverrideError):
        parse_overrides({"set": [{"work": "9154", "field": "title", "value": "x", "source": "s"}]})
    with pytest.raises(OverrideError):
        parse_overrides({"set": [{"work": "9154", "field": "key", "source": "s"}]})
    with pytest.raises(OverrideError):
        parse_overrides({"relink": []})


def test_a_composition_override_may_keep_one_bound() -> None:
    onegin = {"work": "7504", "field": "composition", "value": {"begin": "1877-05"}, "source": "s"}
    assert parse_overrides({"set": [onegin]}).fields[0].value == {"begin": "1877-05", "end": None}
    with pytest.raises(OverrideError):
        parse_overrides({"set": [{**onegin, "value": {"start": "1877-05"}}]})
    with pytest.raises(OverrideError):
        parse_overrides({"set": [{**onegin, "value": {}}]})


def test_a_conflict_override_keeps_the_key_and_records_the_other_value() -> None:
    marche = {"work": "21449", "field": "key", "value": "D major", "source": "MusicBrainz title, 183d925e"}
    overrides = parse_overrides({"conflict": [marche]})
    assert overrides.conflicts[0].value == {"tonic": "D", "mode": "major"}
    record: dict[str, Any] = {
        "key": {"tonic": "D-flat", "mode": "major"},
        "conflicts": None,
        "sources": {"key": "openopus_text_rule_v2"},
    }
    apply_field_overrides({"21449": record}, overrides)
    assert record["key"] == {"tonic": "D-flat", "mode": "major"}
    assert record["conflicts"] == [
        {
            "field": "key",
            "values": [
                {"value": {"tonic": "D-flat", "mode": "major"}, "source": "openopus_text_rule_v2"},
                {"value": {"tonic": "D", "mode": "major"}, "source": "override:MusicBrainz title, 183d925e"},
            ],
        }
    ]
    with pytest.raises(OverrideError):
        parse_overrides({"conflict": [{**marche, "field": "form"}]})
    with pytest.raises(OverrideError):
        parse_overrides({"conflict": [{**marche, "value": "D major or B minor"}]})
    with pytest.raises(ExportError):
        apply_field_overrides({"21449": {**record, "key": None}}, overrides)


def test_only_clean_tier_one_matches_are_linked() -> None:
    clean = {
        "openopus_id": "23611",
        "status": "matched",
        "tier": 1,
        "review": False,
        "musicbrainz_id": K550_MAIN,
        "title": "Symphony no. 40 in G minor, K.550",
        "tier_name": "catalogue_reference",
        "flags": [],
        "target": {"id": K550_MAIN},
        "candidates": [],
    }
    flagged = {**clean, "openopus_id": "23136", "review": True, "flags": ["duplicate_landing"]}
    by_title = {**clean, "openopus_id": "28094", "tier": 5, "tier_name": "title_similarity"}
    assert accepted(clean)
    assert not accepted(flagged)
    assert not accepted(by_title)
    unconfirmed = {**clean, "openopus_id": "23313"}
    respighi = {**clean, "openopus_id": "19835", "musicbrainz_id": "526d2934-b826-4323-9509-2e658486c39c"}
    matched = {"196": [clean, flagged, by_title, unconfirmed], "173": [respighi]}
    links, kept = decide_links(matched, Overrides(unlinks=(Unlink("23611", "test"),)), {"23611"})
    assert {k: v.basis for k, v in links.items()} == {"23313": "catalogue_only"}
    assert {k["openopus_id"]: k["reason"] for k in kept} == {
        "23136": "not_tier_1_clean",
        "28094": "not_tier_1_clean",
        "19835": "review_required",
    }
    links, _ = decide_links(matched, Overrides(), {"23611", "19835"})
    assert (links["23611"].source, links["23611"].basis) == ("musicbrainz_matcher_1.1_tier_1", "series_confirmed")
    assert links["19835"].basis == "series_confirmed"
    reviewed = Overrides(links=(Link("28094", "ecf25ca3-7819-4fdf-9b8c-c323580bfd0e", "test"),))
    links, kept = decide_links(matched, reviewed, set())
    assert links["28094"].basis == "manual_review"
    assert "28094" not in {k["openopus_id"] for k in kept}


def test_the_title_key_wins_a_conflict_and_the_conflict_is_kept() -> None:
    key, source, conflict = merge_keys({"tonic": "G", "mode": "minor"}, {"tonic": "G", "mode": "major"})
    assert key == {"tonic": "G", "mode": "minor"}
    assert source == "openopus_text_rule_v2"
    assert conflict["field"] == "key"
    assert [v["source"] for v in conflict["values"]] == ["openopus_text_rule_v2", "musicbrainz_key_attribute"]
    assert merge_keys({"tonic": "G", "mode": None}, {"tonic": "G", "mode": "minor"})[0] == {
        "tonic": "G",
        "mode": "minor",
    }


def test_movements_are_ordered_and_named_after_the_parent(mozart_classified: dict[str, dict[str, Any]]) -> None:
    parts = movements(mozart_classified[K550_MAIN])
    assert parts is not None
    assert [p["position"] for p in parts] == [1, 2, 3, 4]
    assert parts[0]["title"] == "I. Molto allegro"


def _child(identifier: str, title: str, ordering_key: int | None) -> dict[str, Any]:
    return {"id": identifier, "title": title, "attributes": [], "ordering_key": ordering_key, "in_catalogue": True}


def test_a_movement_listed_twice_appears_once_at_its_ordered_place() -> None:
    gavotta = "8bad4e97-b815-3b57-8919-c5c5308c9b21"
    pulcinella = {
        "id": "3a80ecea-095d-4050-9a94-a5928530b8c1",
        "title": "Pulcinella",
        "children": [
            _child(gavotta, "Pulcinella: Gavotta con due variazioni", None),
            _child("06bc1dc4-7b5d-30d0-81eb-ad595f45558b", "Pulcinella: Scherzino", 3),
            _child(gavotta, "Pulcinella: Gavotta con due variazioni", 18),
            _child("0878f3ab-1ad5-3472-89b6-aa7eeb6358ea", "Pulcinella: Overture", 1),
        ],
    }
    parts = movements(pulcinella)
    assert parts is not None
    assert [(p["position"], p["title"]) for p in parts] == [
        (1, "Overture"),
        (3, "Scherzino"),
        (18, "Gavotta con due variazioni"),
    ]


def test_a_movement_loses_a_prefix_naming_its_work_but_keeps_its_own_number() -> None:
    trio = {
        "id": "fada62a4-c961-4450-bf47-b1cf35bcaf22",
        "title": "Piano Trio no. 33 In G minor, Hob. XV:19",
        "children": [
            _child(
                "02365634-98af-490a-bead-5162b201ca84",
                "Piano Trio no. 33 In G minor, Hob. XV no. 19: I. Andante presto",
                1,
            )
        ],
    }
    consolations = {
        "id": "f0563d96-5a40-4aa7-a0a6-eb12a3b302a5",
        "title": "Consolations, S. 172",
        "children": [
            _child("d2e75aec-3241-4d1a-8260-212b78b13530", "Consolation in E major, S. 172 no. 1: Andante con moto", 1),
            _child(
                "4b1dd91a-420a-4909-abdf-2ca99afb528d", "Consolation in E major, S. 172 no. 2: Un poco più mosso", 2
            ),
        ],
    }
    albumblatter = {
        "id": "dfc78d2d-98cc-4162-aaee-d29af127c613",
        "title": "Albumblätter, op. 124",
        "children": [
            _child("c8d1ec79-d613-4e1d-bafc-1bbeb3b32451", "Albumblätter op. 124: 4. Walzer. Lebhaft", 4),
        ],
    }
    elgar = {
        "id": "fe9c08b1-c147-4a97-91a4-f07d8e0ca230",
        "title": "Introduction and Allegro for Strings, op. 47",
        "children": [
            _child(
                "8b055dea-f480-48e7-9640-d1580c93fbfb",
                "Introduction and Allegro for Strings, op. 47: III. Fugue: Allegro",
                None,
            ),
            _child(
                "2254fc69-0efd-4574-9476-595752c553ad",
                "Introduction and Allegro for Strings and Orchestra, op. 47: Allegro",
                None,
            ),
        ],
    }
    assert [p["title"] for p in movements(elgar) or []] == ["Allegro", "III. Fugue: Allegro"]
    assert [p["title"] for p in movements(trio) or []] == ["I. Andante presto"]
    assert [p["title"] for p in movements(albumblatter) or []] == ["4. Walzer. Lebhaft"]
    assert [p["title"] for p in movements(consolations) or []] == [
        "Consolation in E major, S. 172 no. 1: Andante con moto",
        "Consolation in E major, S. 172 no. 2: Un poco più mosso",
    ]


def test_a_link_needs_its_number_in_a_musicbrainz_series(registry: Registry, bach_raw: dict[str, Any]) -> None:
    series = [r for r, _ in series_references(bach_raw["8a1809bf-df7a-39b7-9c08-2ded1d44ff6f"], registry, "87")]
    bwv_743 = CatalogueReference.from_json(
        {
            "system": "bwv",
            "label": "BWV",
            "number": "743",
            "sub_number": None,
            "alternates": [],
            "raw": "BWV.743",
            "verified": True,
        }
    )
    assert series_confirmed([bwv_743], series)
    assert not series_confirmed(registry.parse("BWV 744", "87"), series)
    assert not series_confirmed([bwv_743], [])


def test_bare_series_numbers_take_the_system_of_their_series(
    registry: Registry, matching_sample: dict[str, Any]
) -> None:
    raw = {w["id"]: w for w in matching_sample["musicbrainz"]["97"]}["6e13c8c0-f3e6-470d-9e86-41dd9c6cf336"]
    systems = load_series_systems(REPO / "config" / "musicbrainz_series.toml", registry)
    found = [(r.system, r.number, text) for r, text in series_references(raw, registry, "97", systems)]
    assert sorted(found) == [("kirkpatrick", "428", "K. 428"), ("longo", "131", "L. 131")]
    assert series_references(raw, registry, "97") == []
    k428 = registry.parse("Sonata in A major, K.428, L.131", "97")
    assert series_confirmed(k428, (r for r, _ in series_references(raw, registry, "97", systems)))


def test_a_zero_padded_series_number_confirms_the_link_and_keeps_its_text(
    registry: Registry, bach_raw: dict[str, Any]
) -> None:
    raw = bach_raw["526d2934-b826-4323-9509-2e658486c39c"]
    series = series_references(raw, registry, "173")
    assert [(r.system, text) for r, text in series] == [("pedarra", "P. 016")]
    assert series_confirmed(registry.parse("Piano Sonata in F minor, P.16", "173"), (r for r, _ in series))


def test_a_series_number_carrying_its_letter_is_read_in_its_system(
    registry: Registry, bach_raw: dict[str, Any]
) -> None:
    systems = load_series_systems(REPO / "config" / "musicbrainz_series.toml", registry)
    babel = bach_raw["3e19fdc4-d00a-3df9-9dda-a3f3adf61e0b"]
    found = series_references(babel, registry, "190", systems)
    assert [(r.system, r.number, text) for r, text in found] == [("kirchmeyer", "068", "K068")]
    assert found[0][0].identifiers() == registry.parse("Babel, K.68", "190")[0].identifiers()


def test_series_numbers_and_links_come_from_musicbrainz(registry: Registry, bach_raw: dict[str, Any]) -> None:
    raw = bach_raw["8a1809bf-df7a-39b7-9c08-2ded1d44ff6f"]
    assert [(r.system, r.number, text) for r, text in series_references(raw, registry, "87")] == [
        ("bwv", "743", "BWV 743")
    ]
    links = external_links(bach_raw["3c1d42c1-0cdc-402e-8a0b-771b79c60742"])
    assert links == {
        "imslp": ["https://imslp.org/wiki/6_Partitas,_BWV_825-830_(Bach,_Johann_Sebastian)"],
        "wikidata": ["https://www.wikidata.org/wiki/Q2418646"],
    }


def test_linked_work_fields_keep_their_sources(
    registry: Registry, matching_sample: dict[str, Any], mozart_classified: dict[str, dict[str, Any]]
) -> None:
    composer: SourceComposer = next(c for c in matching_sample["composers"] if c["id"] == "196")
    source = _work("23611", "Symphony no. 40 in G minor, K.550", composer, "Orchestral")
    fields = work_fields(
        normalize_work(source, composer, registry), mozart_classified[K550_MAIN], None, registry, "196"
    )
    assert fields["form"] == "Symphony"
    assert fields["sources"]["movements"] == "musicbrainz_parts"
    assert (fields["musicbrainz_type"], fields["sources"]["musicbrainz_type"]) == ("Symphony", "musicbrainz_type")
    assert fields["instruments"] is None
    assert fields["links"] is None
    unlinked = work_fields(normalize_work(source, composer, registry), None, None, registry, "196")
    assert unlinked["movements"] is None
    assert unlinked["alternative_titles"] is None
    assert "musicbrainz_type" not in unlinked["sources"]


def test_duplicates_merge_only_numbered_identical_titles(registry: Registry) -> None:
    records = [
        normalize_work(_work("6286", "Oboe Sonata in F major, HWV.363a", HANDEL, "Chamber"), HANDEL, registry),
        normalize_work(_work("6498", "Oboe Sonata in F major, HWV.363a", HANDEL, "Chamber"), HANDEL, registry),
        normalize_work(_work("14040", "Fugue in D minor ", PACHELBEL, "Keyboard"), PACHELBEL, registry),
        normalize_work(_work("14137", "Fugue in D minor ", PACHELBEL, "Keyboard"), PACHELBEL, registry),
    ]
    records += [
        normalize_work(
            _work("12117", "Concerto for 4 violins in B flat major, RV.553", VIVALDI, "Orchestral"), VIVALDI, registry
        ),
        normalize_work(
            _work("11654", "Concerto for 4 Violins in B flat major, RV.553", VIVALDI, "Orchestral"), VIVALDI, registry
        ),
    ]
    redirects = duplicate_redirects(records, {})
    assert [(r.work, r.into) for r in redirects] == [("6498", "6286"), ("12117", "11654")]
    assert duplicate_redirects(records[:2], {"6286": "a", "6498": "b"}) == []
