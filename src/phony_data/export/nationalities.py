import tomllib
from collections.abc import Iterable
from dataclasses import dataclass
from pathlib import Path

STATUSES = frozenset({"clear", "to_decide", "decided"})
EXPORTED = frozenset({"clear", "decided"})
SOURCES = frozenset({"wikipedia_first_sentence", "wikidata_description", "elie"})


class NationalityError(ValueError):
    pass


@dataclass(frozen=True, slots=True)
class Nationality:
    composer_id: str
    value: str
    source: str
    status: str

    @property
    def exported(self) -> str | None:
        return self.value if self.status in EXPORTED else None


def parse_nationalities(text: str) -> dict[str, Nationality]:
    found: dict[str, Nationality] = {}
    for entry in tomllib.loads(text).get("composer", []):
        composer_id, status, source = str(entry["id"]), entry["status"], entry["source"]
        if status not in STATUSES:
            raise NationalityError(f"Unknown status {status!r} for composer {composer_id}")
        if source not in SOURCES:
            raise NationalityError(f"Unknown source {source!r} for composer {composer_id}")
        if composer_id in found:
            raise NationalityError(f"Composer {composer_id} listed twice")
        found[composer_id] = Nationality(composer_id, str(entry["nationality"]), source, status)
    return found


def load_nationalities(path: Path, composer_ids: Iterable[str]) -> dict[str, Nationality]:
    if not path.exists():
        return {}
    found = parse_nationalities(path.read_text(encoding="utf-8"))
    missing = sorted(set(composer_ids) - set(found), key=int)
    if missing:
        raise NationalityError(f"No nationality entry for composers {missing}")
    return found
