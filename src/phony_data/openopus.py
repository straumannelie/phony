from collections import defaultdict
from dataclasses import dataclass
from typing import TypedDict

from phony_data.jsonio import read_json
from phony_data.paths import Paths
from phony_data.text import clean


class SourceComposer(TypedDict):
    id: str
    name: str
    complete_name: str
    birth: str | None
    death: str | None
    epoch: str
    portrait: str | None


class SourceWork(TypedDict):
    id: str
    composer_id: str
    title: str
    subtitle: str | None
    searchterms: str | None
    popular: str | None
    recommended: str | None
    genre: str


@dataclass(frozen=True, slots=True)
class OpenOpusCatalogue:
    composers: dict[str, SourceComposer]
    works_by_composer: dict[str, list[SourceWork]]

    @property
    def work_count(self) -> int:
        return sum(len(works) for works in self.works_by_composer.values())


def load_catalogue(paths: Paths) -> OpenOpusCatalogue:
    composers: list[SourceComposer] = read_json(paths.processed_composers)
    works: list[SourceWork] = read_json(paths.processed_works)
    by_id = {c["id"]: c for c in composers}
    if len(by_id) != len(composers):
        raise ValueError("Duplicate Open Opus composer IDs")
    if len({w["id"] for w in works}) != len(works):
        raise ValueError("Duplicate Open Opus work IDs")
    grouped: dict[str, list[SourceWork]] = defaultdict(list)
    for work in works:
        if work["composer_id"] not in by_id:
            raise ValueError(f"Work {work['id']} links to unknown composer {work['composer_id']}")
        if not clean(work["title"]):
            raise ValueError(f"Work {work['id']} has an empty title")
        grouped[work["composer_id"]].append(work)
    return OpenOpusCatalogue(by_id, {cid: grouped.get(cid, []) for cid in by_id})
