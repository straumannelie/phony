from collections import defaultdict
from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from typing import Any

from phony_data.text import clean, fold

DUPLICATE_RULE = "duplicate_rule_v2"

type Record = Mapping[str, Any]


@dataclass(frozen=True, slots=True)
class Redirect:
    work: str
    into: str
    reason: str
    source: str


def distinctive(record: Record) -> bool:
    return bool(record["catalogue_references"])


def _group_key(record: Record) -> tuple[str, str, str, str]:
    return (str(record["composer_id"]), fold(record["title"]), fold(record.get("subtitle")), clean(record["genre"]))


def _canonical(records: list[Record], links: Mapping[str, str]) -> Record:
    return min(
        records,
        key=lambda r: (r["id"] not in links, not r["recommended"], not r["popular"], int(r["id"])),
    )


def duplicate_redirects(records: Iterable[Record], links: Mapping[str, str]) -> list[Redirect]:
    groups: dict[tuple[str, str, str, str], list[Record]] = defaultdict(list)
    for record in records:
        groups[_group_key(record)].append(record)
    redirects: list[Redirect] = []
    for members in groups.values():
        if len(members) < 2 or not distinctive(members[0]):
            continue
        targets = {links[r["id"]] for r in members if r["id"] in links}
        if len(targets) > 1:
            continue
        canonical = _canonical(members, links)
        reason = "same composer, folded title, subtitle and genre; title carries a catalogue number"
        redirects.extend(
            Redirect(r["id"], canonical["id"], reason, DUPLICATE_RULE) for r in members if r is not canonical
        )
    return sorted(redirects, key=lambda r: int(r.work))
