import tomllib
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from phony_data.rules.keys import parse_key

SETTABLE_FIELDS = frozenset(
    {
        "form",
        "key",
        "instruments",
        "solo_instruments",
        "catalogue_references",
        "composition",
        "movements",
        "alternative_titles",
    }
)


class OverrideError(ValueError):
    pass


@dataclass(frozen=True, slots=True)
class Link:
    work: str
    musicbrainz: str
    source: str


@dataclass(frozen=True, slots=True)
class Unlink:
    work: str
    reason: str


@dataclass(frozen=True, slots=True)
class Merge:
    work: str
    into: str
    reason: str


@dataclass(frozen=True, slots=True)
class Unmerge:
    work: str
    reason: str


@dataclass(frozen=True, slots=True)
class SetField:
    work: str
    field: str
    value: Any
    source: str


@dataclass(frozen=True, slots=True)
class Conflict:
    work: str
    field: str
    value: dict[str, str | None]
    source: str


@dataclass(frozen=True, slots=True)
class Overrides:
    links: tuple[Link, ...] = ()
    unlinks: tuple[Unlink, ...] = ()
    merges: tuple[Merge, ...] = ()
    unmerges: tuple[Unmerge, ...] = ()
    fields: tuple[SetField, ...] = ()
    conflicts: tuple[Conflict, ...] = ()
    digest_source: dict[str, Any] = field(default_factory=dict)


def _text(item: dict[str, Any], name: str, kind: str) -> str:
    value = item.get(name)
    if not isinstance(value, str) or not value.strip():
        raise OverrideError(f"[[{kind}]] needs a non-empty '{name}': {item}")
    return value.strip()


def _set_field(item: dict[str, Any]) -> SetField:
    name = _text(item, "field", "set")
    if name not in SETTABLE_FIELDS:
        raise OverrideError(f"[[set]] field '{name}' is not settable; choose one of {sorted(SETTABLE_FIELDS)}")
    if ("value" in item) == bool(item.get("clear")):
        raise OverrideError(f"[[set]] needs exactly one of 'value' or 'clear = true': {item}")
    value = item.get("value")
    if name == "composition" and value is not None:
        value = _composition(value)
    return SetField(_text(item, "work", "set"), name, value, _text(item, "source", "set"))


def _composition(value: Any) -> dict[str, str | None]:
    bounds = {"begin", "end"}
    if not isinstance(value, dict) or not value or not set(value) <= bounds:
        raise OverrideError(f"[[set]] composition takes a table with 'begin' and/or 'end': {value}")
    if not all(isinstance(v, str) and v for v in value.values()):
        raise OverrideError(f"[[set]] composition dates must be non-empty strings: {value}")
    return {bound: value.get(bound) for bound in ("begin", "end")}


def _conflict(item: dict[str, Any]) -> Conflict:
    name = _text(item, "field", "conflict")
    if name != "key":
        raise OverrideError(f"[[conflict]] field '{name}' is not supported; only 'key' is")
    key = parse_key(f"in {_text(item, 'value', 'conflict')}").key
    if key is None:
        raise OverrideError(f"[[conflict]] value must name one key, such as 'D major': {item}")
    value = {"tonic": key.tonic, "mode": key.mode}
    return Conflict(_text(item, "work", "conflict"), name, value, _text(item, "source", "conflict"))


def parse_overrides(data: dict[str, Any]) -> Overrides:
    unknown = set(data) - {"link", "unlink", "merge", "unmerge", "set", "conflict"}
    if unknown:
        raise OverrideError(f"Unknown override sections: {sorted(unknown)}")
    return Overrides(
        links=tuple(
            Link(_text(i, "work", "link"), _text(i, "musicbrainz", "link"), _text(i, "source", "link"))
            for i in data.get("link", [])
        ),
        unlinks=tuple(Unlink(_text(i, "work", "unlink"), _text(i, "reason", "unlink")) for i in data.get("unlink", [])),
        merges=tuple(
            Merge(_text(i, "work", "merge"), _text(i, "into", "merge"), _text(i, "reason", "merge"))
            for i in data.get("merge", [])
        ),
        unmerges=tuple(
            Unmerge(_text(i, "work", "unmerge"), _text(i, "reason", "unmerge")) for i in data.get("unmerge", [])
        ),
        fields=tuple(_set_field(i) for i in data.get("set", [])),
        conflicts=tuple(_conflict(i) for i in data.get("conflict", [])),
        digest_source=data,
    )


def load_overrides(path: Path) -> Overrides:
    if not path.exists():
        return Overrides()
    with path.open("rb") as handle:
        return parse_overrides(tomllib.load(handle))
