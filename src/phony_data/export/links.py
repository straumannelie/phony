from collections.abc import Iterable, Mapping, Set
from dataclasses import dataclass
from typing import Any

from phony_data.catalogue import CatalogueReference
from phony_data.export.overrides import Overrides

ACCEPTED_TIER = 1
MATCHER_SOURCE = "musicbrainz_matcher_1.1_tier_1"
SERIES_CONFIRMED = "series_confirmed"
CATALOGUE_ONLY = "catalogue_only"
MANUAL_REVIEW = "manual_review"
REVIEW_REQUIRED = "review_required"
NOT_ACCEPTED = "not_tier_1_clean"
REVIEWED_COMPOSERS = frozenset({"173"})


@dataclass(frozen=True, slots=True)
class LinkDecision:
    musicbrainz_id: str
    source: str
    basis: str


def accepted(record: Mapping[str, Any]) -> bool:
    return record["status"] == "matched" and record["tier"] == ACCEPTED_TIER and not record["review"]


def _same(a: CatalogueReference, b: CatalogueReference) -> bool:
    return a.system == b.system and bool(a.identifiers() & b.identifiers()) and a.sub_number == b.sub_number


def series_confirmed(openopus: Iterable[CatalogueReference], series: Iterable[CatalogueReference]) -> bool:
    own = list(openopus)
    return any(_same(number, reference) for number in series for reference in own)


def _candidate(composer_id: str, record: Mapping[str, Any], reason: str) -> dict[str, Any]:
    return {
        "composer_id": composer_id,
        "reason": reason,
        "openopus_id": record["openopus_id"],
        "title": record["title"],
        "status": record["status"],
        "tier_name": record["tier_name"],
        "flags": record["flags"],
        "matched": record["target"],
        "candidates": [{"id": c["id"], "title": c["title"], "class": c["class"]} for c in record["candidates"]],
    }


def decide_links(
    matched: Mapping[str, Iterable[Mapping[str, Any]]], overrides: Overrides, confirmed: Set[str]
) -> tuple[dict[str, LinkDecision], list[dict[str, Any]]]:
    links: dict[str, LinkDecision] = {}
    kept: list[dict[str, Any]] = []
    for composer_id, records in matched.items():
        for record in records:
            work_id = record["openopus_id"]
            if accepted(record) and work_id in confirmed:
                links[work_id] = LinkDecision(record["musicbrainz_id"], MATCHER_SOURCE, SERIES_CONFIRMED)
            elif accepted(record) and composer_id not in REVIEWED_COMPOSERS:
                links[work_id] = LinkDecision(record["musicbrainz_id"], MATCHER_SOURCE, CATALOGUE_ONLY)
            elif record["target"] or record["candidates"]:
                reason = REVIEW_REQUIRED if accepted(record) else NOT_ACCEPTED
                kept.append(_candidate(composer_id, record, reason))
    for unlink in overrides.unlinks:
        links.pop(unlink.work, None)
    for link in overrides.links:
        links[link.work] = LinkDecision(link.musicbrainz, f"override:{link.source}", MANUAL_REVIEW)
    return links, [k for k in kept if k["openopus_id"] not in links]
