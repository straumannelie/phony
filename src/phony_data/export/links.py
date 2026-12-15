from collections.abc import Iterable, Mapping, Set
from dataclasses import dataclass
from typing import Any

from phony_data.catalogue import CatalogueReference
from phony_data.export.overrides import Overrides

ACCEPTED_TIER = 1
MATCHER_SOURCE = "musicbrainz_matcher_1.1_tier_1_series"
SERIES_UNCONFIRMED = "series_unconfirmed"
NOT_ACCEPTED = "not_tier_1_clean"


@dataclass(frozen=True, slots=True)
class LinkDecision:
    musicbrainz_id: str
    source: str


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
            if accepted(record) and record["openopus_id"] in confirmed:
                links[record["openopus_id"]] = LinkDecision(record["musicbrainz_id"], MATCHER_SOURCE)
            elif record["target"] or record["candidates"]:
                reason = SERIES_UNCONFIRMED if accepted(record) else NOT_ACCEPTED
                kept.append(_candidate(composer_id, record, reason))
    for unlink in overrides.unlinks:
        links.pop(unlink.work, None)
    for link in overrides.links:
        links[link.work] = LinkDecision(link.musicbrainz, f"override:{link.source}")
    return links, kept
