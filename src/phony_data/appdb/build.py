import json
import sqlite3
import stat
from collections.abc import Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from phony_data.appdb.schema import DDL, DEFAULT_SOURCES, NOT_CARRIED, SCHEMA_VERSION, STOP_WORDS, TOKENIZER
from phony_data.appdb.search import catalogue_prefixes, catalogue_tokens, movement_tokens
from phony_data.catalogue import Registry
from phony_data.export.build import EXPORT_VERSION
from phony_data.export.digest import content_digest
from phony_data.paths import Paths

type Record = Mapping[str, Any]
type Row = tuple[Any, ...]


class CatalogueError(ValueError):
    pass


@dataclass(frozen=True, slots=True)
class ExportData:
    manifest: dict[str, Any]
    composers: list[dict[str, Any]]
    works: list[dict[str, Any]]
    search_rows: list[list[str]]
    redirects: list[dict[str, Any]]


@dataclass(frozen=True, slots=True)
class CatalogueResult:
    path: Path
    counts: dict[str, int]
    size: int


def catalogue_path(paths: Paths) -> Path:
    return paths.stage("sqlite") / "phony_catalogue.sqlite"


def _read(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def read_export(directory: Path) -> ExportData:
    composers: list[dict[str, Any]] = _read(directory / "composers.json")
    works = [w for c in composers for w in _read(directory / "works" / f"{c['id']}.json")["works"]]
    return ExportData(
        manifest=_read(directory / "manifest.json"),
        composers=composers,
        works=works,
        search_rows=_read(directory / "search.json")["rows"],
        redirects=_read(directory / "redirects.json"),
    )


def verify_export(directory: Path, export: ExportData) -> None:
    if export.manifest.get("export_version") != EXPORT_VERSION:
        raise CatalogueError(f"Export version {export.manifest.get('export_version')!r}, expected {EXPORT_VERSION}")
    if export.manifest.get("content_digest") != content_digest(directory):
        raise CatalogueError("The export files differ from the manifest's content digest; run phony-data export")
    for record in (*export.composers, *export.works):
        if not record["id"].isdigit():
            raise CatalogueError(f"Identifier {record['id']!r} is not an Open Opus number")


def composer_row(composer: Record) -> Row:
    biography = composer["biography"] or {}
    variants = composer["name_variants"]
    modified = biography.get("modified")
    return (
        int(composer["id"]),
        composer["id"],
        composer["name"],
        composer["complete_name"],
        composer["birth_year"],
        composer["death_year"],
        composer["epoch"],
        composer["nationality"],
        composer["portrait"],
        int(composer["priority"]),
        composer["entries"],
        composer["works"],
        composer["linked_works"],
        composer["wikidata_id"],
        "\n".join(variants) if variants else None,
        biography.get("text"),
        biography.get("source_url"),
        biography.get("revision_url"),
        biography.get("attribution"),
        biography.get("license"),
        biography.get("license_url"),
        None if modified is None else int(modified),
    )


def work_row(work: Record) -> Row:
    key = work["key"] or {}
    composition = work["composition"] or {}
    return (
        int(work["id"]),
        work["id"],
        work["composer_id"],
        work["title"],
        work["subtitle"],
        work["genre"],
        int(work["popular"]),
        int(work["recommended"]),
        work["redirect_to"],
        work["form"],
        key.get("tonic"),
        key.get("mode"),
        composition.get("begin"),
        composition.get("end"),
        work["musicbrainz_id"],
        work["link_basis"],
        work["musicbrainz_type"],
    )


def source_exceptions(work: Record) -> list[Row]:
    return [
        (work["id"], name, source)
        for name, source in sorted(work["sources"].items())
        if name not in NOT_CARRIED and DEFAULT_SOURCES.get(name) != source
    ]


def child_rows(work: Record) -> dict[str, list[Row]]:
    work_id = work["id"]
    return {
        "work_instruments": [(work_id, n, i["name"], i["source"]) for n, i in enumerate(work["instruments"] or [], 1)],
        "work_solo_instruments": [(work_id, n, name) for n, name in enumerate(work["solo_instruments"] or [], 1)],
        "work_catalogue_references": [
            (
                work_id,
                n,
                r["system"],
                r["label"],
                r["number"],
                r["sub_number"],
                json.dumps(r["alternates"], ensure_ascii=False),
                r["display"],
                r["source"],
            )
            for n, r in enumerate(work["catalogue_references"] or [], 1)
        ],
        "movements": [
            (work_id, n, m["position"], m["title"], m["kind"], m["musicbrainz_id"])
            for n, m in enumerate(work["movements"] or [], 1)
        ],
        "work_conflicts": [
            (work_id, c, conflict["field"], v, json.dumps(value["value"], ensure_ascii=False), value["source"])
            for c, conflict in enumerate(work["conflicts"] or [], 1)
            for v, value in enumerate(conflict["values"], 1)
        ],
        "work_sources": source_exceptions(work),
    }


def search_row(work: Record, keywords: str) -> Row:
    return (
        int(work["id"]),
        work["title"],
        catalogue_tokens(work["catalogue_references"]),
        keywords,
        movement_tokens(work["movements"]),
    )


def meta_rows(export: ExportData, counts: Mapping[str, int]) -> list[Row]:
    manifest = export.manifest
    values = {
        "schema_version": str(SCHEMA_VERSION),
        "export_version": manifest["export_version"],
        "content_digest": manifest["content_digest"],
        "overrides_digest": manifest["overrides_digest"],
        "default_sources": json.dumps(DEFAULT_SOURCES, sort_keys=True),
        "not_carried": json.dumps(list(NOT_CARRIED)),
        "source_notes": json.dumps(manifest["sources"], ensure_ascii=False, sort_keys=True),
        "counts": json.dumps(dict(counts), sort_keys=True),
        "tokenizer": TOKENIZER,
    }
    return sorted(values.items())


def _insert(connection: sqlite3.Connection, table: str, rows: list[Row]) -> None:
    if rows:
        marks = ", ".join("?" * len(rows[0]))
        connection.executemany(f"INSERT INTO {table} VALUES ({marks})", rows)


def _fill(connection: sqlite3.Connection, export: ExportData, registry: Registry) -> dict[str, int]:
    _insert(connection, "composers", [composer_row(c) for c in export.composers])
    _insert(
        connection,
        "composer_musicbrainz_artists",
        [(c["id"], n, a) for c in export.composers for n, a in enumerate(c["musicbrainz_artist_ids"], 1)],
    )
    _insert(connection, "works", [work_row(w) for w in export.works])
    children: dict[str, list[Row]] = {}
    for work in export.works:
        for table, rows in child_rows(work).items():
            children.setdefault(table, []).extend(rows)
    for table, rows in children.items():
        _insert(connection, table, rows)
    _insert(connection, "redirects", [(r["from"], r["to"], r["reason"], r["source"]) for r in export.redirects])
    by_id = {w["id"]: w for w in export.works}
    _insert(connection, "work_search", [search_row(by_id[row[0]], row[3]) for row in export.search_rows])
    labels = {r["label"] for w in export.works for r in w["catalogue_references"] or []}
    prefixes = catalogue_prefixes(registry, labels)
    _insert(connection, "catalogue_prefixes", [(p, c) for p, canonicals in prefixes.items() for c in canonicals])
    _insert(connection, "search_stop_words", [(word,) for word in sorted(STOP_WORDS)])
    counts = {
        "composers": len(export.composers),
        "entries": len(export.works),
        "works": len(export.search_rows),
        "redirects": len(export.redirects),
        "linked": sum(1 for w in export.works if w["musicbrainz_id"] and w["redirect_to"] is None),
        "movements": len(children.get("movements", [])),
    }
    _insert(connection, "meta", meta_rows(export, counts))
    return counts


def _check_built(connection: sqlite3.Connection) -> None:
    for table in ("works_fts", "movements_fts", "composers_fts"):
        connection.execute(f"INSERT INTO {table}({table}) VALUES ('rebuild')")
        connection.execute(f"INSERT INTO {table}({table}, rank) VALUES ('integrity-check', 1)")
    broken = connection.execute("PRAGMA foreign_key_check").fetchall()
    if broken:
        raise CatalogueError(f"Foreign keys broken: {broken[:5]}")


def build_catalogue(directory: Path, registry: Registry, target: Path) -> CatalogueResult:
    export = read_export(directory)
    verify_export(directory, export)
    target.parent.mkdir(parents=True, exist_ok=True)
    draft = target.with_suffix(".tmp")
    draft.unlink(missing_ok=True)
    connection = sqlite3.connect(draft)
    try:
        connection.executescript(DDL)
        counts = _fill(connection, export, registry)
        _check_built(connection)
        connection.execute(f"PRAGMA user_version = {SCHEMA_VERSION}")
        connection.commit()
        connection.execute("VACUUM")
    finally:
        connection.close()
    draft.chmod(stat.S_IRUSR | stat.S_IRGRP | stat.S_IROTH)
    draft.replace(target)
    return CatalogueResult(target, counts, target.stat().st_size)
