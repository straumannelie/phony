from typing import Any

import pytest

from phony_data.catalogue import Registry
from phony_data.musicbrainz.classify import classify_catalogue
from phony_data.musicbrainz.match import match_catalogue, name_variants, ordinal
from phony_data.musicbrainz.usage import usage
from phony_data.normalize import normalize_work


@pytest.fixture(scope="module")
def outcomes(registry: Registry, matching_sample: dict[str, Any]) -> dict[str, dict[str, Any]]:
    composers = {c["id"]: c for c in matching_sample["composers"]}
    results: dict[str, dict[str, Any]] = {}
    for composer_id, raw_works in matching_sample["musicbrainz"].items():
        classified = classify_catalogue(
            {w["id"]: w for w in raw_works}, matching_sample["artists"][composer_id], composer_id, registry
        )
        entries = [
            normalize_work(w, composers[composer_id], registry)
            for w in matching_sample["openopus"]
            if w["composer_id"] == composer_id
        ]
        results.update({r["openopus_id"]: r for r in match_catalogue(entries, classified)})
    return results


@pytest.mark.parametrize(
    ("openopus_id", "status", "tier", "target"),
    [
        ("23646", "matched", 1, "3b11692b-cdc7-4107-9708-e5b9ee386af3"),
        ("23128", "matched", 1, "d4abeff1-5db2-470e-968f-f66be99c6049"),
        ("23140", "matched", 1, "4469dadb-2ffb-48b7-aef0-881311fdd7c9"),
        ("23265", "matched", 1, "dc0852de-4f17-4821-9390-7602516e0ab9"),
        ("23465", "matched", 1, "feebcba6-7100-42c4-9500-5a0bccb1daf3"),
        ("24407", "matched", 1, "e49c8de1-bbd9-446e-ac59-c1966792c1e3"),
        ("28094", "matched", 3, "ecf25ca3-7819-4fdf-9b8c-c323580bfd0e"),
        ("27216", "matched", 4, "5910bfb5-ff4f-4728-a518-f51a4130f9ba"),
        ("24386", "matched", 5, "a5c78b93-a252-4518-b293-8c38e8a822f1"),
    ],
)
def test_matched_entries(
    outcomes: dict[str, dict[str, Any]], openopus_id: str, status: str, tier: int, target: str
) -> None:
    record = outcomes[openopus_id]
    assert (record["status"], record["tier"]) == (status, tier)
    assert record["musicbrainz_id"] == target


@pytest.mark.parametrize(
    ("openopus_id", "status", "flag"),
    [
        ("23237", "unmatched", "title_mismatch"),
        ("23325", "ambiguous", "ordinal_conflict"),
        ("23545", "ambiguous", "instrument_conflict"),
        ("23613", "ambiguous", "only_other_hand_candidates"),
        ("23649", "ambiguous", "reference_in_part_only"),
        ("27198", "ambiguous", "insufficient_margin"),
        ("24446", "ambiguous", "only_other_hand_candidates"),
    ],
)
def test_entries_left_for_review(outcomes: dict[str, dict[str, Any]], openopus_id: str, status: str, flag: str) -> None:
    record = outcomes[openopus_id]
    assert record["status"] == status
    assert flag in record["flags"]
    assert record["musicbrainz_id"] is None
    assert record["review"]


def test_requiem_keeps_the_original_over_completions(outcomes: dict[str, dict[str, Any]]) -> None:
    record = outcomes["23646"]
    assert record["target"]["class"] == "work"
    assert any(r["veto"] == "version_by_other_hand" for r in record["rejected"])


def test_cadenzas_give_way_to_the_concerto(outcomes: dict[str, dict[str, Any]]) -> None:
    assert "form_filter:1" in outcomes["23140"]["evidence"]


def test_own_arrangement_is_accepted_on_its_own_number(outcomes: dict[str, dict[str, Any]]) -> None:
    record = outcomes["23265"]
    assert record["target"]["class"] == "arrangement"
    assert "own_arrangement" in record["evidence"]


def test_two_entries_on_one_work_are_flagged(outcomes: dict[str, dict[str, Any]]) -> None:
    assert outcomes["23122"]["musicbrainz_id"] == outcomes["23265"]["musicbrainz_id"]
    assert outcomes["23122"]["shared_with"] == ["23265"]
    assert "duplicate_landing" in outcomes["24509"]["flags"]


def test_musicbrainz_duplicates_resolve_to_the_structured_entity(outcomes: dict[str, dict[str, Any]]) -> None:
    assert any(e.startswith("tiebreak:musicbrainz_duplicates:") for e in outcomes["24407"]["evidence"])


def test_reference_found_only_in_a_movement_offers_the_movement_and_its_work(
    outcomes: dict[str, dict[str, Any]],
) -> None:
    titles = [c["title"] for c in outcomes["23649"]["candidates"]]
    assert titles == [
        "Symphony no. 50 in D major, K. 141a: III. Presto, K. 161/163",
        "Symphony no. 50 in D major, K. 141a",
    ]


def test_name_variants_strip_scoring_and_descriptors(registry: Registry) -> None:
    title = "Dance Suite for orchestra, op. 32"
    assert name_variants(title, registry.parse(title, "218")) == ("dance suite for orchestra", "dance suite")
    assert name_variants("Carissima, for small orchestra", ()) == ("carissima for small orchestra", "carissima")
    assert "the starlight express" not in name_variants("The Starlight Express, suite from the incidental music", ())
    assert "concerto" not in name_variants("Concerto for Cello and Orchestra in E minor", ())


def test_ordinal_ignores_catalogue_sub_numbers(registry: Registry) -> None:
    title = "Keyboard Concerto in G major, K.107 no. 2"
    assert ordinal(title, registry.parse(title, "196")) is None
    assert ordinal("Concerto for Piano no. 20 in D minor, K. 466: I. Allegro", ()) == "20"


def test_version_chain_keeps_the_original_and_flags_a_richer_revision(outcomes: dict[str, dict[str, Any]]) -> None:
    record = outcomes["23611"]
    assert record["musicbrainz_id"] == "9b2cef67-a5f8-4132-b928-a728bda34c27"
    assert "version_chain:original_kept_over:724cdab2-00ea-4aa2-b2b4-9d246d3672e0" in record["evidence"]
    assert "version_choice" in record["flags"]


def test_rule_usage_counts_real_outcomes(outcomes: dict[str, dict[str, Any]]) -> None:
    rows = {(r["group"], r["rule"]): r for r in usage({"pilot": outcomes.values()})}
    assert rows[("tier", "catalogue_reference")]["total"] >= 6
    assert rows[("fallback", "only_other_hand_candidates (tiers 1-4)")]["total"] >= 1
    assert rows[("withhold", "title_mismatch")]["total"] >= 1
