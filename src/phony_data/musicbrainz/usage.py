from collections.abc import Callable, Iterable, Mapping
from dataclasses import dataclass
from typing import Any

type Record = Mapping[str, Any]


def _tier(name: str) -> Callable[[Record], bool]:
    return lambda r: r["tier_name"] == name and r["status"] in {"matched", "ambiguous"}


def _veto(prefix: str) -> Callable[[Record], bool]:
    return lambda r: any(str(c["veto"]).split(":")[0] == prefix for c in r["rejected"])


def _evidence(prefix: str) -> Callable[[Record], bool]:
    return lambda r: any(str(e).startswith(prefix) for e in r["evidence"])


def _flag(name: str, status: str | None = None, tiers: frozenset[int] | None = None) -> Callable[[Record], bool]:
    return lambda r: (
        name in r["flags"] and (status is None or r["status"] == status) and (tiers is None or r["tier"] in tiers)
    )


@dataclass(frozen=True, slots=True)
class Rule:
    name: str
    group: str
    applies: Callable[[Record], bool]


EARLY = frozenset({1, 2, 3, 4})
RULES: tuple[Rule, ...] = (
    Rule("catalogue_reference", "tier", _tier("catalogue_reference")),
    Rule("number_within_catalogue", "tier", _tier("number_within_catalogue")),
    Rule("form_ordinal_scoring", "tier", _tier("form_ordinal_scoring")),
    Rule("form_key_scoring", "tier", _tier("form_key_scoring")),
    Rule("title_similarity", "tier", _tier("title_similarity")),
    Rule("not_credited_as_composer", "veto", _veto("not_credited_as_composer")),
    Rule("noise", "veto", _veto("noise")),
    Rule("ancestor_noise", "veto", _veto("ancestor_noise")),
    Rule("arrangement", "veto", _veto("arrangement")),
    Rule("version_by_other_hand", "veto", _veto("version_by_other_hand")),
    Rule("ancestor_arrangement", "veto", _veto("ancestor_arrangement")),
    Rule("ancestor_version_by_other_hand", "veto", _veto("ancestor_version_by_other_hand")),
    Rule("part_type", "veto", _veto("part_type")),
    Rule("reference_conflict", "veto", _veto("reference_conflict")),
    Rule("sub_number_conflict", "veto", _veto("sub_number_conflict")),
    Rule("ordinal_conflict", "veto", _veto("ordinal_conflict")),
    Rule("form_conflict", "veto", _veto("form_conflict")),
    Rule("own_arrangement", "exception", _evidence("own_arrangement")),
    Rule("kept_enclosing", "filter", _evidence("kept_enclosing")),
    Rule("main_entity", "filter", _evidence("main_entity")),
    Rule("version_by_scoring", "filter", _evidence("version_by_scoring")),
    Rule("preferred_class", "filter", _evidence("preferred_class")),
    Rule("form_filter", "filter", _evidence("form_filter")),
    Rule("instrument_filter", "filter", _evidence("instrument_filter")),
    Rule("key", "tie-break", _evidence("tiebreak:key")),
    Rule("extended_titles_dropped", "tie-break", _evidence("extended_titles_dropped")),
    Rule("untailed_title", "tie-break", _evidence("tiebreak:untailed_title")),
    Rule("tailed_titles_dropped", "tie-break", _evidence("tailed_titles_dropped")),
    Rule("title_similarity", "tie-break", _evidence("tiebreak:title_similarity")),
    Rule("musicbrainz_duplicates", "tie-break", _evidence("tiebreak:musicbrainz_duplicates")),
    Rule("title_mismatch", "withhold", _flag("title_mismatch")),
    Rule("ordinal_conflict", "withhold", _flag("ordinal_conflict", "ambiguous")),
    Rule("instrument_conflict", "withhold", _flag("instrument_conflict", "ambiguous")),
    Rule("key_conflict", "withhold", _flag("key_conflict", "ambiguous")),
    Rule("several_candidates", "withhold", _flag("several_candidates")),
    Rule("insufficient_margin", "withhold", _flag("insufficient_margin")),
    Rule("version_unresolved", "withhold", _flag("version_unresolved")),
    Rule("grouped_entry", "withhold", _flag("grouped_entry")),
    Rule("reference_elsewhere", "withhold", _flag("reference_elsewhere")),
    Rule("reference_in_part_only", "fallback", _flag("reference_in_part_only")),
    Rule("part_only_candidates", "fallback", _flag("part_only_candidates")),
    Rule("only_other_hand_candidates (tiers 1-4)", "fallback", _flag("only_other_hand_candidates", tiers=EARLY)),
    Rule("only_other_hand_candidates (tier 5)", "fallback", _flag("only_other_hand_candidates", tiers=frozenset({5}))),
    Rule("duplicate_landing", "review", _flag("duplicate_landing", "matched")),
    Rule("form_differs", "review", _flag("form_differs", "matched")),
    Rule("key_conflict", "review", _flag("key_conflict", "matched")),
    Rule("instrument_conflict", "review", _flag("instrument_conflict", "matched")),
    Rule("reference_unconfirmed", "review", _flag("reference_unconfirmed", "matched")),
)


def usage(matched: Mapping[str, Iterable[Record]]) -> list[dict[str, Any]]:
    rows = []
    entries = {composer: list(records) for composer, records in matched.items()}
    for rule in RULES:
        counts = {composer: sum(1 for r in records if rule.applies(r)) for composer, records in entries.items()}
        rows.append({"group": rule.group, "rule": rule.name, "total": sum(counts.values()), "by_composer": counts})
    return rows
