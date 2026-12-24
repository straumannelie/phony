from collections.abc import Mapping
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from phony_data.catalogue import CatalogueReference, Registry
from phony_data.composers import ComposerIdentity, load_identities
from phony_data.config import load_priority
from phony_data.export.biographies import without_orphaned_punctuation
from phony_data.export.digest import content_digest
from phony_data.export.duplicates import Redirect, duplicate_redirects
from phony_data.export.enrich import load_series_systems, series_references, work_fields
from phony_data.export.lifespan import death_year
from phony_data.export.links import LinkDecision, accepted, decide_links, series_confirmed
from phony_data.export.nationalities import load_nationalities
from phony_data.export.overrides import Overrides, load_overrides
from phony_data.jsonio import digest_json, read_json, write_compact_json, write_json
from phony_data.musicbrainz.cache import load_best
from phony_data.musicbrainz.stage import classified_path, matched_path
from phony_data.normalize import partition_path
from phony_data.paths import Paths
from phony_data.text import fold
from phony_data.wikidata import load_name_entities, name_variants

EXPORT_VERSION = "phony_export_1"
SEARCH_FIELDS = ("id", "composer_id", "title", "text")
SOURCES = {
    "openopus": "Open Opus catalogue (composers, works, genres, portraits)",
    "openopus_text_rule_v2": "Phony rules applied to Open Opus titles",
    "ensemble_convention": "Instruments implied by a named ensemble (string quartet, piano trio...)",
    "musicbrainz": "MusicBrainz works, CC0",
    "wikipedia": "Composer biographies, CC BY-SA 4.0, with revision link and attribution; "
    "punctuation orphaned at the start of a parenthesis removed",
    "wikidata": "Composer identifiers, CC0",
}


class ExportError(ValueError):
    pass


@dataclass(frozen=True, slots=True)
class ExportResult:
    directory: Path
    counts: dict[str, int]


def overrides_path(paths: Paths) -> Path:
    return paths.decisions / "overrides.toml"


def nationalities_path(paths: Paths) -> Path:
    return paths.decisions / "composer_nationalities.toml"


def export_directory(paths: Paths) -> Path:
    return paths.stage("export")


def unlinked_candidates_path(paths: Paths) -> Path:
    return paths.stage("musicbrainz") / "unlinked_candidates.json"


def _apply_redirect_overrides(computed: list[Redirect], overrides: Overrides, ids: set[str]) -> dict[str, Redirect]:
    redirects = {r.work: r for r in computed}
    for unmerge in overrides.unmerges:
        redirects.pop(unmerge.work, None)
    for merge in overrides.merges:
        if merge.work not in ids or merge.into not in ids or merge.work == merge.into:
            raise ExportError(f"Invalid merge override {merge}")
        redirects[merge.work] = Redirect(merge.work, merge.into, merge.reason, "override")
    for redirect in redirects.values():
        if redirect.into in redirects:
            raise ExportError(f"Redirect chain through {redirect.into}; point {redirect.work} at the final work")
    return redirects


def apply_field_overrides(works: dict[str, dict[str, Any]], overrides: Overrides) -> None:
    for change in overrides.fields:
        record = works.get(change.work)
        if record is None:
            raise ExportError(f"Field override for unknown work {change.work}")
        record[change.field] = change.value
        if change.value is None:
            record["sources"].pop(change.field, None)
        else:
            record["sources"][change.field] = f"override:{change.source}"
    for conflict in overrides.conflicts:
        record = works.get(conflict.work)
        if record is None or not record.get(conflict.field):
            raise ExportError(f"Conflict override for {conflict.work} needs a work with a {conflict.field}")
        mine = {"value": record[conflict.field], "source": record["sources"][conflict.field]}
        theirs = {"value": conflict.value, "source": f"override:{conflict.source}"}
        record["conflicts"] = [*(record["conflicts"] or []), {"field": conflict.field, "values": [mine, theirs]}]


def biography(record: Mapping[str, Any]) -> dict[str, Any] | None:
    text, page = record.get("biography"), record.get("wikipedia")
    if not text or not page:
        return None
    cleaned = without_orphaned_punctuation(text)
    return {
        "text": cleaned,
        "source_url": page.get("url"),
        "revision_url": page.get("revision_url"),
        "attribution": page.get("attribution"),
        "license": page.get("license"),
        "license_url": page.get("license_url"),
        "modified": cleaned != text or page.get("extract_modified"),
    }


def _work_record(
    normalized: Mapping[str, Any], fields: dict[str, Any], link: LinkDecision | None, redirect: Redirect | None
) -> dict[str, Any]:
    subtitle = normalized.get("subtitle") or None
    sources = {"title": "openopus", "genre": "openopus", **fields.pop("sources")}
    if subtitle:
        sources["subtitle"] = "openopus"
    if link:
        sources["musicbrainz_id"] = link.source
    return {
        "id": str(normalized["id"]),
        "composer_id": str(normalized["composer_id"]),
        "title": normalized["title"],
        "subtitle": subtitle,
        "genre": normalized["genre"],
        "popular": bool(normalized["popular"]),
        "recommended": bool(normalized["recommended"]),
        "redirect_to": redirect.into if redirect else None,
        **fields,
        "musicbrainz_id": link.musicbrainz_id if link else None,
        "link_basis": link.basis if link else None,
        "sources": sources,
    }


def _composer_names(paths: Paths, composers: list[dict[str, Any]]) -> dict[str, list[str]]:
    with_ids = [c for c in composers if c.get("wikidata_id")]
    entities = load_name_entities(paths.wikimedia_cache, (c["wikidata_id"] for c in with_ids)) if with_ids else {}
    return {c["id"]: name_variants(entities.get(c["wikidata_id"]) or {}) for c in with_ids}


def _search_text(normalized: Mapping[str, Any], record: Mapping[str, Any], names: list[str]) -> str:
    parts = [str(normalized["search_text"]), *(record["alternative_titles"] or []), *names]
    parts += [r["display"] for r in record["catalogue_references"] or []]
    tokens = fold(" ".join(parts)).casefold().split()
    return " ".join(dict.fromkeys(tokens))


def _series_confirmed_links(
    paths: Paths,
    registry: Registry,
    identities: Mapping[str, ComposerIdentity],
    normalized: Mapping[str, list[dict[str, Any]]],
    matched: Mapping[str, list[dict[str, Any]]],
    *,
    series_systems: Mapping[str, str],
) -> set[str]:
    confirmed: set[str] = set()
    for composer_id, records in matched.items():
        candidates = [r for r in records if accepted(r)]
        if not candidates:
            continue
        cached = load_best(paths, identities[composer_id].artist_id)
        raw = cached.works if cached else {}
        by_id = {str(w["id"]): w for w in normalized[composer_id]}
        for record in candidates:
            own = [CatalogueReference.from_json(r) for r in by_id[record["openopus_id"]]["catalogue_references"]]
            series = series_references(raw.get(record["musicbrainz_id"]), registry, composer_id, series_systems)
            if series_confirmed(own, (reference for reference, _ in series)):
                confirmed.add(record["openopus_id"])
    return confirmed


def build_export(paths: Paths, registry: Registry) -> ExportResult:
    overrides = load_overrides(overrides_path(paths))
    priority = set(load_priority(paths.priority_composers).composer_ids)
    identities = load_identities(paths)
    composers_source: list[dict[str, Any]] = read_json(paths.enriched_composers)
    normalized = {c["id"]: read_json(partition_path(paths, c["id"]))["works"] for c in composers_source}
    matched = {
        cid: read_json(matched_path(paths, cid))["entries"] for cid in normalized if matched_path(paths, cid).exists()
    }
    series_systems = load_series_systems(paths.musicbrainz_series, registry)
    confirmed = _series_confirmed_links(paths, registry, identities, normalized, matched, series_systems=series_systems)
    links, unlinked = decide_links(matched, overrides, confirmed)
    all_records = [w for works in normalized.values() for w in works]
    ids = {str(w["id"]) for w in all_records}
    if len(ids) != len(all_records):
        raise ExportError("Duplicate Open Opus work IDs")
    unknown = {link for link in links if link not in ids}
    if unknown:
        raise ExportError(f"Links for unknown works: {sorted(unknown)}")
    redirects = _apply_redirect_overrides(
        duplicate_redirects(all_records, {k: v.musicbrainz_id for k, v in links.items()}), overrides, ids
    )
    works: dict[str, dict[str, Any]] = {}
    search_rows: list[list[str]] = []
    for composer_id, records in normalized.items():
        classified: dict[str, Any] = {}
        raw: dict[str, Any] = {}
        if any(str(r["id"]) in links for r in records):
            classified = {w["id"]: w for w in read_json(classified_path(paths, composer_id))["works"]}
            cached = load_best(paths, identities[composer_id].artist_id)
            raw = cached.works if cached else {}
        for record in records:
            work_id = str(record["id"])
            link = links.get(work_id)
            target = link.musicbrainz_id if link else None
            fields = work_fields(
                record,
                classified.get(target) if target else None,
                raw.get(target) if target else None,
                registry,
                composer_id,
                series_systems=series_systems,
            )
            works[work_id] = _work_record(record, fields, link, redirects.get(work_id))
    apply_field_overrides(works, overrides)
    by_id = {str(r["id"]): r for r in all_records}
    names = _composer_names(paths, composers_source)
    for work_id, record in works.items():
        if record["redirect_to"] is None:
            text = _search_text(by_id[work_id], record, names.get(record["composer_id"], []))
            search_rows.append([work_id, record["composer_id"], record["title"], text])
    nationalities = load_nationalities(nationalities_path(paths), (c["id"] for c in composers_source))
    directory = export_directory(paths)
    composers = []
    for source in composers_source:
        own = [w for w in works.values() if w["composer_id"] == source["id"]]
        composers.append(
            {
                "id": source["id"],
                "name": source["name"],
                "complete_name": source["complete_name"],
                "birth_year": source.get("birth_year"),
                "death_year": death_year(source),
                "epoch": source["epoch"],
                "nationality": nationalities[source["id"]].exported if source["id"] in nationalities else None,
                "portrait": source.get("portrait"),
                "priority": source["id"] in priority,
                "entries": len(own),
                "works": sum(1 for w in own if w["redirect_to"] is None),
                "linked_works": sum(1 for w in own if w["musicbrainz_id"] and w["redirect_to"] is None),
                "biography": biography(source),
                "wikidata_id": source.get("wikidata_id"),
                "name_variants": names.get(source["id"]) or None,
                "musicbrainz_artist_ids": list(source.get("musicbrainz_artist_ids") or []),
            }
        )
        write_compact_json(directory / "works" / f"{source['id']}.json", {"composer_id": source["id"], "works": own})
    redirect_rows = [
        {"from": r.work, "to": r.into, "reason": r.reason, "source": r.source}
        for r in sorted(redirects.values(), key=lambda r: int(r.work))
    ]
    write_compact_json(directory / "composers.json", composers)
    write_compact_json(directory / "redirects.json", redirect_rows)
    write_compact_json(directory / "search.json", {"fields": list(SEARCH_FIELDS), "rows": search_rows})
    write_json(unlinked_candidates_path(paths), unlinked)
    counts = {
        "composers": len(composers),
        "entries": len(works),
        "works": len(search_rows),
        "redirects": len(redirect_rows),
        "linked": sum(1 for w in works.values() if w["musicbrainz_id"] and w["redirect_to"] is None),
        "unlinked_with_candidates": len(unlinked),
    }
    write_json(
        directory / "manifest.json",
        {
            "export_version": EXPORT_VERSION,
            "generated_at": datetime.now(UTC).isoformat(timespec="seconds"),
            "overrides_digest": digest_json(overrides.digest_source),
            "content_digest": content_digest(directory),
            "counts": counts,
            "sources": SOURCES,
            "files": ["composers.json", "works/<composer_id>.json", "search.json", "redirects.json"],
        },
    )
    return ExportResult(directory, counts)
