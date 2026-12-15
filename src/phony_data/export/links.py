from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from typing import Any

from phony_data.export.overrides import Overrides

ACCEPTED_TIER = 1
MATCHER_SOURCE = "musicbrainz_matcher_1.1_tier_1"


@dataclass(frozen=True, slots=True)
class LinkDecision:
    musicbrainz_id: str
    source: str


def accepted(record: Mapping[str, Any]) -> bool:
    return record["status"] == "matched" and record["tier"] == ACCEPTED_TIER and not record["review"]


def _candidate(composer_id: str, record: Mapping[str, Any]) -> dict[str, Any]:
    return {
        "composer_id": composer_id,
        "openopus_id": record["openopus_id"],
        "title": record["title"],
        "status": record["status"],
        "tier_name": record["tier_name"],
        "flags": record["flags"],
        "matched": record["target"],
        "candidates": [{"id": c["id"], "title": c["title"], "class": c["class"]} for c in record["candidates"]],
    }


def decide_links(
    matched: Mapping[str, Iterable[Mapping[str, Any]]], overrides: Overrides
) -> tuple[dict[str, LinkDecision], list[dict[str, Any]]]:
    links: dict[str, LinkDecision] = {}
    kept: list[dict[str, Any]] = []
    for composer_id, records in matched.items():
        for record in records:
            if accepted(record):
                links[record["openopus_id"]] = LinkDecision(record["musicbrainz_id"], MATCHER_SOURCE)
            elif record["target"] or record["candidates"]:
                kept.append(_candidate(composer_id, record))
    for unlink in overrides.unlinks:
        links.pop(unlink.work, None)
    for link in overrides.links:
        links[link.work] = LinkDecision(link.musicbrainz, f"override:{link.source}")
    return links, kept
