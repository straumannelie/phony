import tomllib
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True, slots=True)
class PriorityList:
    version: str
    composer_ids: tuple[str, ...]
    names: dict[str, str]

    def __contains__(self, composer_id: object) -> bool:
        return composer_id in self.names


def load_priority(path: Path) -> PriorityList:
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    entries = data["composer"]
    ids = tuple(str(e["openopus_id"]) for e in entries)
    if len(set(ids)) != len(ids):
        raise ValueError("Duplicate composer in priority list")
    return PriorityList(data["version"], ids, {str(e["openopus_id"]): e["name"] for e in entries})
