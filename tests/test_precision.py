from typing import Any

import pytest

from phony_data.catalogue import Registry
from phony_data.musicbrainz import match, precision
from phony_data.musicbrainz.classify import classify_catalogue
from phony_data.normalize import normalize_work


@pytest.mark.parametrize(
    ("errors", "trials", "bound"),
    [(0, 150, 0.0198), (1, 240, 0.0196), (2, 315, 0.0199), (0, 149, 0.0199), (2, 300, 0.0209)],
)
def test_upper_bound_matches_acceptance_table(errors: int, trials: int, bound: float) -> None:
    assert precision.upper_bound(errors, trials) == pytest.approx(bound, abs=1e-4)


def test_upper_bound_degenerate_cases() -> None:
    assert precision.upper_bound(0, 0) == 1.0
    assert precision.upper_bound(3, 3) == 1.0


def test_allocate_respects_minimum_size_and_total() -> None:
    shares = precision.allocate({"catalogue_reference": 500, "title_similarity": 30, "form_key_scoring": 4}, 100, 10)
    assert shares["form_key_scoring"] == 4
    assert shares["title_similarity"] >= 10
    assert sum(shares.values()) == 100


def _records() -> list[dict[str, Any]]:
    return [
        {"composer_id": "196", "openopus_id": str(i), "status": "matched", "tier_name": tier, "musicbrainz_id": None}
        for i, tier in enumerate(["catalogue_reference"] * 40 + ["title_similarity"] * 8, start=23000)
    ]


def test_draw_is_deterministic_and_stratified() -> None:
    first = precision.draw(_records(), 20, 5, seed=7)
    assert first == precision.draw(_records(), 20, 5, seed=7)
    assert sum(1 for r in first if r["tier_name"] == "title_similarity") >= 5
    assert len(first) == 20


def test_score_counts_errors_and_unsure() -> None:
    sample = [
        {"composer_id": "196", "openopus_id": "1", "tier_name": "t", "musicbrainz_id": "a"},
        {"composer_id": "196", "openopus_id": "2", "tier_name": "t", "musicbrainz_id": "b"},
        {"composer_id": "196", "openopus_id": "3", "tier_name": "t", "musicbrainz_id": "c"},
    ]
    labels = {"1": {"label": "a"}, "2": {"label": "none"}, "3": {"label": "unsure"}}
    result = precision.score(sample, labels)
    assert result["strata"]["t"]["correct"] == 1
    assert result["strata"]["t"]["error"] == 1
    assert result["strata"]["t"]["unsure"] == 1
    assert result["errors"][0]["gold"] == "none"


def test_packet_hides_answer_and_keeps_chosen(registry: Registry, matching_sample: dict[str, Any]) -> None:
    composer = next(c for c in matching_sample["composers"] if c["id"] == "196")
    work = next(w for w in matching_sample["openopus"] if w["id"] == "23128")
    raw = {w["id"]: w for w in matching_sample["musicbrainz"]["196"]}
    classified = classify_catalogue(raw, matching_sample["artists"]["196"], "196", registry)
    normalized = normalize_work(work, composer, registry)
    chosen = "d4abeff1-5db2-470e-968f-f66be99c6049"
    built = precision.packet(normalized, "Mozart", chosen, classified, seed=1)
    ids = [c["id"] for c in built["candidates"]]
    assert chosen in ids
    assert len(ids) <= precision.PACKET_SIZE
    assert "musicbrainz_id" not in built
    entry = match.entry_from_normalized(normalized)
    targets = [match.target_from_classified(r) for r in classified]
    assert {t.id for t in targets if match.shares_reference(entry, t)} <= set(ids) or len(ids) == precision.PACKET_SIZE


def test_relation_text_reads_direction() -> None:
    titles = {"x": "Requiem"}
    assert precision.relation_text("arrangement:backward:x", titles) == "arrangement of: Requiem"
    assert precision.relation_text("arrangement:forward:x", titles) == "has arrangement: Requiem"
