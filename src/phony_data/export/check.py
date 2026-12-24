import json
import re
from collections import Counter, defaultdict
from collections.abc import Mapping
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from phony_data.export.biographies import ORPHANED_PUNCTUATION
from phony_data.export.digest import content_digest
from phony_data.export.duplicates import DUPLICATE_RULE
from phony_data.text import fold

UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
DATE = re.compile(r"^\d{4}(-\d{2}(-\d{2})?)?$")
ALWAYS = frozenset({"id", "composer_id", "title", "genre", "popular", "recommended", "redirect_to", "sources"})
NULLABLE = frozenset(
    {
        "subtitle",
        "form",
        "key",
        "instruments",
        "solo_instruments",
        "catalogue_references",
        "composition",
        "movements",
        "alternative_titles",
        "musicbrainz_id",
        "link_basis",
        "musicbrainz_type",
        "links",
        "conflicts",
    }
)
SOURCES = frozenset(
    {
        "openopus",
        "openopus_text_rule_v2",
        "ensemble_convention",
        "musicbrainz_type",
        "musicbrainz_key_attribute",
        "musicbrainz_title_rule",
        "musicbrainz_series",
        "musicbrainz_composer_relation_dates",
        "musicbrainz_parts",
        "musicbrainz_title_and_aliases",
        "musicbrainz_url_relations",
        "musicbrainz_matcher_1.1_tier_1",
    }
)
OVERRIDE_SOURCE = "override:"
LINK_BASES = frozenset({"series_confirmed", "catalogue_only", "manual_review"})
REDIRECT_SOURCES = frozenset({DUPLICATE_RULE, "override"})
TONICS = frozenset(f"{n}{a}" for n in "ABCDEFG" for a in ("", "-flat", "-sharp"))
MODES = frozenset({"major", "minor", None})
NEEDS_SOURCE = (
    "subtitle",
    "musicbrainz_type",
    "form",
    "key",
    "solo_instruments",
    "composition",
    "movements",
    "alternative_titles",
    "links",
    "musicbrainz_id",
)
MUSICBRAINZ_ONLY = ("composition", "movements", "alternative_titles", "musicbrainz_type", "links")
REFERENCE_KEYS = frozenset({"system", "label", "number", "sub_number", "alternates", "display", "source"})
MOVEMENT_KEYS = frozenset({"position", "title", "kind", "musicbrainz_id"})
SEARCH_FIELDS = ["id", "composer_id", "title", "text"]
EARLIEST_AGE = 4
LONGEST_LIFE = 105

type Work = Mapping[str, Any]


@dataclass(slots=True)
class CheckResult:
    errors: dict[str, list[str]] = field(default_factory=lambda: defaultdict(list))
    notes: dict[str, list[str]] = field(default_factory=lambda: defaultdict(list))

    def error(self, kind: str, detail: str) -> None:
        self.errors[kind].append(detail)

    def note(self, kind: str, detail: str) -> None:
        self.notes[kind].append(detail)


def _read(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _year(value: str | None) -> int | None:
    return int(value[:4]) if value and value[:4].isdigit() else None


def _known_source(value: str) -> bool:
    return value in SOURCES or value.startswith(OVERRIDE_SOURCE)


def check_biography(composer: Mapping[str, Any], result: CheckResult) -> None:
    biography = composer["biography"]
    if biography and (orphan := ORPHANED_PUNCTUATION.search(biography["text"])):
        result.error("biography_orphaned_punctuation", f"{composer['id']} {composer['name']} {orphan.group()!r}")


def _check_composers(composers: list[dict[str, Any]], result: CheckResult) -> None:
    ids = [c["id"] for c in composers]
    for composer_id, count in Counter(ids).items():
        if count > 1 or not isinstance(composer_id, str):
            result.error("composer_id", repr(composer_id))
    for c in composers:
        born, died = c["birth_year"], c["death_year"]
        if born is not None and died is not None and not 0 < died - born <= LONGEST_LIFE:
            result.error("composer_years", f"{c['id']} {c['name']} {born}-{died}")
        for name in ("birth_year", "nationality", "biography", "portrait", "wikidata_id"):
            if not c[name]:
                result.note(f"composer_{name}_missing", f"{c['id']} {c['name']}")
        check_biography(c, result)
        variants = c["name_variants"]
        if variants is not None and (
            not variants
            or len(variants) != len(set(variants))
            or not all(isinstance(v, str) and v.strip() and "\n" not in v for v in variants)
        ):
            result.error("composer_name_variants", c["id"])
        if len(c["musicbrainz_artist_ids"]) != 1:
            result.note("composer_musicbrainz_artists", f"{c['id']} {c['name']} {len(c['musicbrainz_artist_ids'])}")


def _check_shape(work_id: str, work: Work, result: CheckResult) -> bool:
    keys = set(work)
    if keys != ALWAYS | NULLABLE:
        result.error("work_keys", f"{work_id} {sorted(keys ^ (ALWAYS | NULLABLE))}")
        return False
    if not work_id.isdigit():
        result.error("work_id_format", work_id)
    title = work["title"]
    if not title or title != title.strip() or "  " in title:
        result.error("work_title", f"{work_id} {title!r}")
    if not work["genre"]:
        result.error("work_genre", work_id)
    if not isinstance(work["popular"], bool) or not isinstance(work["recommended"], bool):
        result.error("work_flags", work_id)
    for name in NULLABLE:
        if work[name] in ([], {}, ""):
            result.error("empty_instead_of_null", f"{work_id} {name}")
    return True


def _check_link(work_id: str, work: Work, result: CheckResult) -> None:
    linked = work["musicbrainz_id"] is not None
    if linked != (work["link_basis"] is not None) or work["link_basis"] not in LINK_BASES | {None}:
        result.error("link_basis", f"{work_id} {work['link_basis']}")
    if linked and not UUID.match(work["musicbrainz_id"]):
        result.error("musicbrainz_id_format", work_id)
    if not linked:
        for name in MUSICBRAINZ_ONLY:
            if work[name] is not None:
                result.error("musicbrainz_field_on_unlinked_work", f"{work_id} {name}")


def _check_sources(work_id: str, work: Work, result: CheckResult) -> None:
    sources = work["sources"]
    for name in NEEDS_SOURCE:
        if (work[name] is not None) != (name in sources):
            result.error("field_and_source_disagree", f"{work_id} {name}")
    for name, value in sources.items():
        if name not in ALWAYS | NULLABLE or not _known_source(value):
            result.error("unknown_source", f"{work_id} {name}={value}")


def _check_values(work_id: str, work: Work, result: CheckResult) -> None:
    key = work["key"]
    if key and (set(key) != {"tonic", "mode"} or key["tonic"] not in TONICS or key["mode"] not in MODES):
        result.error("key_value", f"{work_id} {key}")
    names = [i["name"] for i in work["instruments"] or []]
    for instrument in work["instruments"] or []:
        if set(instrument) != {"name", "source"} or not _known_source(instrument["source"]):
            result.error("instrument_value", f"{work_id} {instrument}")
    if len(names) != len(set(names)):
        result.error("instrument_duplicate", f"{work_id} {names}")
    for solo in work["solo_instruments"] or []:
        if solo not in names:
            result.error("solo_instrument_not_in_instruments", f"{work_id} {solo}")
    for reference in work["catalogue_references"] or []:
        if set(reference) != REFERENCE_KEYS or not _known_source(reference["source"]) or not reference["number"]:
            result.error("catalogue_reference_value", f"{work_id} {reference}")
    for conflict in work["conflicts"] or []:
        if conflict["field"] != "key":
            result.error("conflict_field", f"{work_id} {conflict['field']}")


def _check_composition(work_id: str, work: Work, composer: Mapping[str, Any], result: CheckResult) -> None:
    composition = work["composition"]
    if not composition:
        return
    if set(composition) != {"begin", "end"} or composition == {"begin": None, "end": None}:
        result.error("composition_shape", f"{work_id} {composition}")
        return
    for value in composition.values():
        if value is not None and not DATE.match(value):
            result.error("composition_date_format", f"{work_id} {value}")
    begin, end = _year(composition["begin"]), _year(composition["end"])
    if begin and end and begin > end:
        result.error("composition_begin_after_end", f"{work_id} {composition}")
    born, died = composer["birth_year"], composer["death_year"]
    for year in (y for y in (begin, end) if y is not None):
        if (born is not None and year < born + EARLIEST_AGE) or (died is not None and year > died):
            result.error("composition_outside_life", f"{work_id} {composer['name']} {born}-{died} {composition}")
            break


def _check_movements(work_id: str, work: Work, result: CheckResult) -> None:
    movements = work["movements"]
    if not movements:
        return
    ids = [m["musicbrainz_id"] for m in movements]
    if len(ids) != len(set(ids)) or work["musicbrainz_id"] in ids:
        result.error("movement_duplicate", work_id)
    for movement in movements:
        if set(movement) != MOVEMENT_KEYS or not movement["title"]:
            result.error("movement_value", f"{work_id} {movement}")
    positions = [m["position"] for m in movements if m["position"] is not None]
    if len(positions) < len(movements):
        result.note("movement_position_null", work_id)
    if positions and positions != list(range(1, len(positions) + 1)):
        result.note("movement_position_gap_or_repeat", f"{work_id} {positions[:12]}")
    titles = Counter(m["title"] for m in movements)
    if max(titles.values()) > 1:
        result.note("movement_title_repeated", f"{work_id} {[t for t, n in titles.items() if n > 1][:3]}")


def _check_redirects(redirects: list[dict[str, Any]], works: dict[str, Work], result: CheckResult) -> None:
    by_source = {r["from"]: r for r in redirects}
    if len(by_source) != len(redirects):
        result.error("redirect_duplicate", "")
    for redirect in redirects:
        origin, target = works.get(redirect["from"]), works.get(redirect["to"])
        if origin is None or target is None:
            result.error("redirect_unknown_work", str(redirect))
            continue
        if redirect["to"] in by_source:
            result.error("redirect_chain", str(redirect))
        if origin["composer_id"] != target["composer_id"] or origin["redirect_to"] != redirect["to"]:
            result.error("redirect_mismatch", str(redirect))
        if redirect["source"] not in REDIRECT_SOURCES:
            result.error("redirect_source", str(redirect))
        if origin["musicbrainz_id"] and origin["musicbrainz_id"] != target["musicbrainz_id"]:
            result.error("redirect_from_other_link", str(redirect))
    for work_id, work in works.items():
        if work["redirect_to"] is not None and work_id not in by_source:
            result.error("redirect_missing", work_id)


def _check_links_unique(live: dict[str, Work], result: CheckResult) -> None:
    by_target: dict[str, list[str]] = defaultdict(list)
    for work_id, work in live.items():
        if work["musicbrainz_id"]:
            by_target[work["musicbrainz_id"]].append(work_id)
    for target, ids in by_target.items():
        if len(ids) > 1:
            result.error("musicbrainz_work_shared", f"{target} <- {ids}")


def _check_search(search: Mapping[str, Any], live: dict[str, Work], result: CheckResult) -> None:
    if search["fields"] != SEARCH_FIELDS:
        result.error("search_fields", str(search["fields"]))
        return
    rows = search["rows"]
    ids = [row[0] for row in rows]
    if len(ids) != len(set(ids)) or set(ids) != set(live):
        result.error("search_rows", f"{len(set(ids) ^ set(live))} rows differ from the works not redirected")
    for work_id, composer_id, title, text in rows:
        work = live.get(work_id)
        if work is None:
            continue
        if composer_id != work["composer_id"] or title != work["title"]:
            result.error("search_row_mismatch", work_id)
        tokens = text.split()
        if text != fold(text) or not set(fold(title).split()) <= set(tokens):
            result.error("search_text", work_id)


def _check_counts(
    composers: list[dict[str, Any]],
    works: dict[str, Work],
    redirects: list[dict[str, Any]],
    manifest: Mapping[str, Any],
    result: CheckResult,
) -> None:
    live = {k: w for k, w in works.items() if w["redirect_to"] is None}
    for c in composers:
        own = [w for w in works.values() if w["composer_id"] == c["id"]]
        alive = [w for w in own if w["redirect_to"] is None]
        linked = sum(1 for w in alive if w["musicbrainz_id"])
        if (c["entries"], c["works"], c["linked_works"]) != (len(own), len(alive), linked):
            result.error("composer_counts", c["id"])
        if linked and not c["priority"]:
            result.error("links_outside_priority", c["id"])
    actual = {
        "composers": len(composers),
        "entries": len(works),
        "works": len(live),
        "redirects": len(redirects),
        "linked": sum(1 for w in live.values() if w["musicbrainz_id"]),
    }
    for name, value in actual.items():
        if manifest["counts"].get(name) != value:
            result.error("manifest_counts", f"{name}: manifest {manifest['counts'].get(name)}, files {value}")


def check_export(directory: Path) -> CheckResult:
    result = CheckResult()
    composers: list[dict[str, Any]] = _read(directory / "composers.json")
    _check_composers(composers, result)
    by_id = {c["id"]: c for c in composers}
    works: dict[str, Work] = {}
    files = sorted((directory / "works").glob("*.json"))
    if {f.stem for f in files} != set(by_id):
        result.error("work_files", str(sorted({f.stem for f in files} ^ set(by_id))))
    for path in files:
        data = _read(path)
        for work in data["works"]:
            if work["id"] in works or work["composer_id"] != path.stem or data["composer_id"] != path.stem:
                result.error("work_file_entry", f"{path.name} {work['id']}")
            works[work["id"]] = work
    for work_id, work in works.items():
        if not _check_shape(work_id, work, result) or work["composer_id"] not in by_id:
            continue
        _check_link(work_id, work, result)
        _check_sources(work_id, work, result)
        _check_values(work_id, work, result)
        _check_composition(work_id, work, by_id[work["composer_id"]], result)
        _check_movements(work_id, work, result)
    live = {k: w for k, w in works.items() if w["redirect_to"] is None}
    redirects: list[dict[str, Any]] = _read(directory / "redirects.json")
    _check_redirects(redirects, works, result)
    _check_links_unique(live, result)
    _check_search(_read(directory / "search.json"), live, result)
    manifest = _read(directory / "manifest.json")
    _check_counts(composers, works, redirects, manifest, result)
    if manifest.get("content_digest") != content_digest(directory):
        result.error("manifest_content_digest", "the export files differ from the manifest's content digest")
    return result
