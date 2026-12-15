import re
import tomllib
from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Literal

from phony_data.jsonio import digest_json

type Grammar = Literal[
    "plain",
    "opus",
    "appendix",
    "lettered",
    "slash_pair",
    "colon_group",
    "roman_slash",
    "hoboken",
    "twv",
    "kochel",
]

ALL_COMPOSERS = "*"

_NUM = r"\d+[a-zA-Z]{0,2}"
_RANGE = rf"(?:\s*[-–]\s*{_NUM})?"
_KOCHEL_ITEM = r"(?:Anh\.?\s*(?:[A-Z]\s?)?)?\d+(?:[.,]\d+)?[a-zA-Z]{0,3}|deest"
_KOCHEL_SEPARATOR = r"\s*[/+]\s*(?:KV?\d?\.?\s*)?"

GRAMMARS: Mapping[str, str] = {
    "plain": rf"{_NUM}{_RANGE}",
    "opus": rf"(?:posth?\.?\s*)?{_NUM}{_RANGE}",
    "appendix": rf"(?:(?:Anh|App)\.?\s*)?(?:[A-Z]\s?)?{_NUM}{_RANGE}",
    "lettered": rf"(?:[A-Z][A-Za-z]{{0,3}}\.?\s?)?{_NUM}{_RANGE}(?:\s*/\s*{_NUM})?",
    "slash_pair": rf"{_NUM}(?:\s*/\s*{_NUM})?{_RANGE}",
    "colon_group": rf"(?:\d+\s*:\s*)?{_NUM}{_RANGE}",
    "roman_slash": rf"(?:[IVXivx]+[a-z]?\s*/\s*)?{_NUM}{_RANGE}",
    "hoboken": rf"[IVX]+[a-z]?\s*:?\s*(?:[A-Z][a-z]?)?{_NUM}{_RANGE}",
    "twv": rf"\d{{1,2}}\s*:\s*(?:[A-Za-z]{{1,3}}\s?)?{_NUM}{_RANGE}",
    "kochel": rf"(?:{_KOCHEL_ITEM})(?:{_KOCHEL_SEPARATOR}(?:{_KOCHEL_ITEM}))*",
}

_SUB_NUMBER = r"(?:\s*,?\s*(?:no|nr|n)\.?\s*(?P<sub>\d+[a-z]?))?"
_BOUNDARY_AFTER = r"(?![\w])"


@dataclass(frozen=True, slots=True)
class CatalogueSystem:
    key: str
    label: str
    name: str | None
    composers: frozenset[str]
    prefixes: tuple[str, ...]
    grammar: Grammar
    dotless: bool
    verified: bool
    source: str | None

    def applies_to(self, composer_id: str) -> bool:
        return ALL_COMPOSERS in self.composers or composer_id in self.composers

    def pattern(self) -> re.Pattern[str]:
        alternatives = []
        for prefix in sorted(self.prefixes, key=len, reverse=True):
            if len(prefix) == 1:
                separator = r"\.?\s?" if self.dotless else r"\.\s?"
                alternatives.append(re.escape(prefix) + separator)
            else:
                alternatives.append(f"(?i:{re.escape(prefix)})" + r"\.?\s*")
        prefix_group = "(?:" + "|".join(alternatives) + ")"
        body = GRAMMARS[self.grammar]
        return re.compile(rf"(?<![\w]){prefix_group}(?P<body>{body}){_SUB_NUMBER}{_BOUNDARY_AFTER}")

    def describe(self) -> dict[str, object]:
        return {
            "key": self.key,
            "label": self.label,
            "name": self.name,
            "composers": sorted(self.composers),
            "prefixes": list(self.prefixes),
            "grammar": self.grammar,
            "dotless": self.dotless,
            "verified": self.verified,
            "source": self.source,
        }


@dataclass(frozen=True, slots=True)
class CatalogueReference:
    system: str
    label: str
    number: str
    sub_number: str | None
    alternates: tuple[str, ...]
    raw: str
    verified: bool

    def identifiers(self) -> frozenset[str]:
        return frozenset(canonical_number(self.system, n) for n in (self.number, *self.alternates))

    def to_json(self) -> dict[str, object]:
        return {
            "system": self.system,
            "label": self.label,
            "number": self.number,
            "sub_number": self.sub_number,
            "alternates": list(self.alternates),
            "raw": self.raw,
            "verified": self.verified,
        }

    @classmethod
    def from_json(cls, value: Mapping[str, object]) -> CatalogueReference:
        sub = value["sub_number"]
        alternates = value["alternates"]
        assert isinstance(alternates, list)
        return cls(
            system=str(value["system"]),
            label=str(value["label"]),
            number=str(value["number"]),
            sub_number=None if sub is None else str(sub),
            alternates=tuple(str(a) for a in alternates),
            raw=str(value["raw"]),
            verified=bool(value["verified"]),
        )


CASE_INSENSITIVE_SYSTEMS = frozenset({"opus", "kochel"})


def _squash(value: str) -> str:
    return " ".join(value.replace("–", "-").split())


def _kochel_items(body: str) -> list[str]:
    return [_squash(re.sub(r"^KV?\d?\.?\s*", "", part)) for part in re.split(r"\s*[/+]\s*", body)]


def canonical_number(system: str, number: str) -> str:
    value = number.replace("–", "-")
    value = re.sub(r"\s+", "", value)
    value = re.sub(r"(?<!\d)\.|\.(?!\d)", "", value)
    value = re.sub(r"(?<![\d.])0+(?=\d)", "", value)
    if system == "opus":
        value = re.sub(r"^posth?", "", value)
    if system == "hoboken":
        value = re.sub(r"^([IVX]+[a-z]?):?", r"\1:", value)
    if system in CASE_INSENSITIVE_SYSTEMS:
        value = value.lower()
    return value


class Registry:
    def __init__(self, version: str, systems: Iterable[CatalogueSystem]) -> None:
        self.version = version
        self.systems = tuple(systems)
        keys = [s.key for s in self.systems]
        if len(keys) != len(set(keys)):
            raise ValueError("Duplicate catalogue system keys")
        self._patterns = {s.key: s.pattern() for s in self.systems}
        self._by_key = {s.key: s for s in self.systems}

    @classmethod
    def load(cls, path: Path) -> Registry:
        data = tomllib.loads(path.read_text(encoding="utf-8"))
        sources: dict[str, str] = data.get("sources", {})
        systems = []
        for entry in data["system"]:
            grammar = entry["grammar"]
            if grammar not in GRAMMARS:
                raise ValueError(f"Unknown grammar {grammar!r} for {entry['key']}")
            source_key = entry.get("source")
            if entry["verified"] and source_key not in sources:
                raise ValueError(f"Verified system {entry['key']} needs a known source")
            systems.append(
                CatalogueSystem(
                    key=entry["key"],
                    label=entry["label"],
                    name=entry.get("name"),
                    composers=frozenset(entry["composers"]),
                    prefixes=tuple(entry["prefixes"]),
                    grammar=grammar,
                    dotless=bool(entry.get("dotless", False)),
                    verified=bool(entry["verified"]),
                    source=sources.get(source_key) if source_key else None,
                )
            )
        return cls(data["version"], systems)

    def system(self, key: str) -> CatalogueSystem:
        return self._by_key[key]

    def for_composer(self, composer_id: str) -> tuple[CatalogueSystem, ...]:
        return tuple(s for s in self.systems if s.applies_to(composer_id))

    def composer_digest(self, composer_id: str) -> str:
        return digest_json([s.describe() for s in self.for_composer(composer_id)])

    def parse(self, text: str, composer_id: str) -> list[CatalogueReference]:
        found: list[tuple[int, int, CatalogueReference]] = []
        for system in self.for_composer(composer_id):
            for match in self._patterns[system.key].finditer(text):
                reference = _reference(system, match)
                if reference is not None:
                    found.append((match.start(), match.end(), reference))
        found.sort(key=lambda item: (item[0], -(item[1] - item[0])))
        chosen: list[tuple[int, int, CatalogueReference]] = []
        for start, end, reference in found:
            if all(end <= s or start >= e for s, e, _ in chosen):
                chosen.append((start, end, reference))
        return [reference for _, _, reference in sorted(chosen, key=lambda item: item[0])]


def _reference(system: CatalogueSystem, match: re.Match[str]) -> CatalogueReference | None:
    body = match.group("body")
    sub_number = match.group("sub")
    alternates: tuple[str, ...] = ()
    if system.grammar == "kochel":
        items = [i for i in _kochel_items(body) if i != "deest"]
        if not items:
            return None
        number = items[0]
        kept = []
        for item in items[1:]:
            if re.fullmatch(r"\d", item):
                sub_number = sub_number or item
            elif item not in kept and item != number:
                kept.append(item)
        alternates = tuple(kept)
    else:
        number = _squash(body)
    return CatalogueReference(
        system=system.key,
        label=system.label,
        number=number,
        sub_number=sub_number,
        alternates=alternates,
        raw=_squash(match.group(0)),
        verified=system.verified,
    )
