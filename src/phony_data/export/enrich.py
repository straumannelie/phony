import re
import tomllib
from collections.abc import Mapping
from difflib import SequenceMatcher
from pathlib import Path
from typing import Any

from phony_data.catalogue import CatalogueReference, Registry
from phony_data.rules.instruments import instruments_in
from phony_data.text import fold

OPENOPUS_RULE = "openopus_text_rule_v2"
ENSEMBLE_CONVENTION = "ensemble_convention"
MUSICBRAINZ_TYPE = "musicbrainz_type"
MUSICBRAINZ_KEY = "musicbrainz_key_attribute"
MUSICBRAINZ_TITLE_RULE = "musicbrainz_title_rule"
MUSICBRAINZ_SERIES = "musicbrainz_series"
MUSICBRAINZ_COMPOSER_DATES = "musicbrainz_composer_relation_dates"
MUSICBRAINZ_PARTS = "musicbrainz_parts"
MUSICBRAINZ_ALIASES = "musicbrainz_title_and_aliases"
MUSICBRAINZ_URLS = "musicbrainz_url_relations"
LINK_HOSTS = {"imslp": "imslp.org", "wikidata": "wikidata.org"}
PREFIX_SIMILARITY = 0.85
MIN_SHARED = 2
TITLE_SEPARATOR = re.compile(r"\s?:\s")

type Record = Mapping[str, Any]


def _key(value: Record | None) -> dict[str, str | None] | None:
    if not value or not value.get("tonic"):
        return None
    return {"tonic": value["tonic"], "mode": value.get("mode")}


def merge_keys(openopus: Record | None, musicbrainz: Record | None) -> tuple[dict[str, Any] | None, str | None, Any]:
    mine, theirs = _key(openopus), _key(musicbrainz)
    if mine and theirs:
        modes = {mine["mode"], theirs["mode"]} - {None}
        if mine["tonic"] != theirs["tonic"] or len(modes) > 1:
            conflict = {
                "field": "key",
                "values": [{"value": mine, "source": OPENOPUS_RULE}, {"value": theirs, "source": MUSICBRAINZ_KEY}],
            }
            return mine, OPENOPUS_RULE, conflict
        chosen = mine if mine["mode"] or not theirs["mode"] else theirs
        return chosen, OPENOPUS_RULE if chosen is mine else MUSICBRAINZ_KEY, None
    if mine:
        return mine, OPENOPUS_RULE, None
    if theirs:
        return theirs, MUSICBRAINZ_KEY, None
    return None, None, None


def _reference_json(reference: CatalogueReference, display: str, source: str) -> dict[str, Any]:
    return {
        "system": reference.system,
        "label": reference.label,
        "number": reference.number,
        "sub_number": reference.sub_number,
        "alternates": list(reference.alternates),
        "display": display,
        "source": source,
    }


def load_series_systems(path: Path, registry: Registry) -> dict[str, str]:
    if not path.exists():
        return {}
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    systems = {str(entry["id"]): str(entry["system"]) for entry in data.get("series", [])}
    unknown = sorted(set(systems.values()) - {s.key for s in registry.systems})
    if unknown:
        raise ValueError(f"Unknown catalogue systems in {path.name}: {unknown}")
    return systems


def _without_prefix(number: str, prefixes: tuple[str, ...]) -> str:
    for prefix in sorted(prefixes, key=len, reverse=True):
        rest = number[len(prefix) :].lstrip(". ")
        if number.startswith(prefix) and rest[:1].isdigit():
            return rest
    return number


def _series_numbers(
    number: str, series_id: str, registry: Registry, composer_id: str, series_systems: Mapping[str, str]
) -> list[tuple[CatalogueReference, str]]:
    direct = registry.parse(number, composer_id)
    key = series_systems.get(series_id)
    if direct or key is None:
        return [(reference, number) for reference in direct]
    system = registry.system(key)
    if not system.applies_to(composer_id):
        return []
    bare = _without_prefix(number, system.prefixes)
    text = f"{system.label} {bare}"
    shown = number if bare != number else text
    return [(reference, shown) for reference in registry.parse(text, composer_id) if reference.system == key]


def series_references(
    raw: Record | None, registry: Registry, composer_id: str, series_systems: Mapping[str, str] | None = None
) -> list[tuple[CatalogueReference, str]]:
    found: list[tuple[CatalogueReference, str]] = []
    for relation in (raw or {}).get("relations", []):
        if relation.get("target-type") != "series":
            continue
        number = (relation.get("attribute-values") or {}).get("number")
        if isinstance(number, str) and number.strip():
            series_id = str((relation.get("series") or {}).get("id", ""))
            found.extend(_series_numbers(number.strip(), series_id, registry, composer_id, series_systems or {}))
    return found


def catalogue_references(
    normalized: Record,
    raw: Record | None,
    registry: Registry,
    composer_id: str,
    series_systems: Mapping[str, str] | None = None,
) -> list[dict[str, Any]] | None:
    seen: set[tuple[str, frozenset[str], str | None]] = set()
    result = []
    openopus = [(CatalogueReference.from_json(r), r["raw"], OPENOPUS_RULE) for r in normalized["catalogue_references"]]
    series = [
        (ref, text, MUSICBRAINZ_SERIES) for ref, text in series_references(raw, registry, composer_id, series_systems)
    ]
    for reference, display, source in [*openopus, *series]:
        identity = (reference.system, reference.identifiers(), reference.sub_number)
        if any(s == identity[0] and ids & identity[1] and sub == identity[2] for s, ids, sub in seen):
            continue
        seen.add(identity)
        result.append(_reference_json(reference, display, source))
    return result or None


def instruments(normalized: Record, classified: Record | None) -> list[dict[str, str]] | None:
    listed = [{"name": i["name"], "source": i["provenance"]} for i in normalized["instruments"]]
    if listed:
        return listed
    if classified:
        head = str(classified["title"]).split(":", 1)[0]
        return [{"name": n, "source": MUSICBRAINZ_TITLE_RULE} for n in instruments_in(fold(head))] or None
    return None


def _parent_likeness(prefix: str, parent: str) -> float | None:
    words, parent_words = fold(prefix).split(), fold(parent).split()
    if not words:
        return None
    likeness = SequenceMatcher(None, " ".join(words), " ".join(parent_words)).ratio()
    if set(words) <= set(parent_words):
        return likeness
    digits = {w for w in words if w.isdigit()}
    if likeness >= PREFIX_SIMILARITY and digits <= {w for w in parent_words if w.isdigit()}:
        return likeness
    return None


def _splits(title: str) -> dict[str, str]:
    return {
        title[: m.start()].strip(): title[m.end() :].strip()
        for m in TITLE_SEPARATOR.finditer(title)
        if title[m.end() :].strip()
    }


def _shared_prefix(titles: list[str]) -> str | None:
    if len(titles) < MIN_SHARED:
        return None
    shared = set.intersection(*(set(_splits(t)) for t in titles))
    return max(shared, key=len) if shared else None


def _movement_title(child: str, parent: str, shared: str | None) -> str:
    splits = _splits(child)
    if shared is not None and shared in splits:
        return splits[shared]
    likeness = {p: s for p in splits if (s := _parent_likeness(p, parent)) is not None}
    if not likeness:
        return child
    return splits[max(likeness, key=lambda p: (likeness[p], len(p)))]


def _natural(text: str) -> tuple[str | int, ...]:
    return tuple(int(t) if i % 2 else t for i, t in enumerate(re.split(r"(\d+)", fold(text))))


def _distinct_children(children: list[Record]) -> list[Record]:
    ordered = sorted(
        children,
        key=lambda c: (c["ordering_key"] is None, c["ordering_key"] or 0, _natural(c["title"])),
    )
    seen: set[str] = set()
    distinct = []
    for child in ordered:
        if child["id"] not in seen:
            seen.add(child["id"])
            distinct.append(child)
    return distinct


def movements(classified: Record | None) -> list[dict[str, Any]] | None:
    if not classified or not classified["children"]:
        return None
    ordered = _distinct_children(classified["children"])
    shared = _shared_prefix([child["title"] for child in ordered])
    return [
        {
            "position": child["ordering_key"],
            "title": _movement_title(child["title"], classified["title"], shared),
            "kind": child["attributes"][0] if child["attributes"] else None,
            "musicbrainz_id": child["id"],
        }
        for child in ordered
    ]


def alternative_titles(normalized: Record, classified: Record | None) -> list[str] | None:
    if not classified:
        return None
    seen = {fold(str(normalized["title"]))}
    titles = []
    for name in [classified["title"], *(a["name"] for a in classified["aliases"])]:
        if fold(name) not in seen:
            seen.add(fold(name))
            titles.append(name)
    return titles or None


def external_links(raw: Record | None) -> dict[str, list[str]] | None:
    found: dict[str, list[str]] = {}
    for relation in (raw or {}).get("relations", []):
        url = (relation.get("url") or {}).get("resource") if relation.get("target-type") == "url" else None
        for name, host in LINK_HOSTS.items():
            if isinstance(url, str) and host in url and url not in found.get(name, []):
                found.setdefault(name, []).append(url)
    return found or None


def work_fields(
    normalized: Record,
    classified: Record | None,
    raw: Record | None,
    registry: Registry,
    composer_id: str,
    *,
    series_systems: Mapping[str, str] | None = None,
) -> dict[str, Any]:
    sources: dict[str, str] = {}
    conflicts = []
    form = normalized.get("form")
    if form:
        sources["form"] = OPENOPUS_RULE
    elif classified and classified.get("type"):
        form = classified["type"]
        sources["form"] = MUSICBRAINZ_TYPE
    key, key_source, key_conflict = merge_keys(normalized.get("key"), classified.get("key") if classified else None)
    if key_source:
        sources["key"] = key_source
    if key_conflict:
        conflicts.append(key_conflict)
    solo = list(normalized["solo_instruments"]) or None
    if solo:
        sources["solo_instruments"] = OPENOPUS_RULE
    composition = dict(classified["composition"]) if classified and classified.get("composition") else None
    if composition:
        sources["composition"] = MUSICBRAINZ_COMPOSER_DATES
    parts = movements(classified)
    if parts:
        sources["movements"] = MUSICBRAINZ_PARTS
    titles = alternative_titles(normalized, classified)
    if titles:
        sources["alternative_titles"] = MUSICBRAINZ_ALIASES
    links = external_links(raw)
    if links:
        sources["links"] = MUSICBRAINZ_URLS
    work_type = classified.get("type") if classified else None
    if work_type:
        sources["musicbrainz_type"] = MUSICBRAINZ_TYPE
    return {
        "form": form,
        "key": key,
        "instruments": instruments(normalized, classified),
        "solo_instruments": solo,
        "catalogue_references": catalogue_references(normalized, raw, registry, composer_id, series_systems),
        "composition": composition,
        "movements": parts,
        "alternative_titles": titles,
        "musicbrainz_id": classified["id"] if classified else None,
        "musicbrainz_type": work_type,
        "links": links,
        "sources": sources,
        "conflicts": conflicts or None,
    }
