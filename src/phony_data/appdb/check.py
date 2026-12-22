import json
import sqlite3
import tomllib
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from phony_data.appdb.build import ExportData, read_export
from phony_data.appdb.install import FIX, expected_digest, file_digest, installed_database
from phony_data.appdb.schema import DEFAULT_SOURCES, NOT_CARRIED, SCHEMA_VERSION, STOP_WORDS
from phony_data.appdb.search import (
    catalogue_prefixes,
    catalogue_tokens,
    load_prefixes,
    load_stop_words,
    movement_tokens,
    search_composers,
    search_works,
)
from phony_data.catalogue import Registry
from phony_data.export.check import CheckResult
from phony_data.export.digest import content_digest

SEARCHERS: dict[str, Callable[[sqlite3.Connection, str, int], list[str]]] = {
    "work": search_works,
    "composer": search_composers,
}
SHOWN_RESULTS = 3


@dataclass(frozen=True, slots=True)
class SearchCheck:
    query: str
    kind: str
    expect: str
    note: str
    within: int = 1


@dataclass(frozen=True, slots=True)
class SearchOutcome:
    check: SearchCheck
    results: list[str]

    @property
    def passed(self) -> bool:
        return self.check.expect in self.results[: self.check.within]


def load_search_checks(path: Path) -> list[SearchCheck]:
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    checks = [
        SearchCheck(i["query"], i["kind"], i["expect"], i.get("note", ""), i.get("within", 1))
        for i in data.get("search", [])
    ]
    for check in checks:
        if check.kind not in SEARCHERS:
            raise ValueError(f"Unknown search kind {check.kind!r} for {check.query!r}")
    return checks


def open_read_only(path: Path) -> sqlite3.Connection:
    return sqlite3.connect(f"{path.resolve().as_uri()}?mode=ro", uri=True)


def carried_work(work: Mapping[str, Any]) -> dict[str, Any]:
    kept = {name: value for name, value in work.items() if name not in NOT_CARRIED}
    kept["sources"] = {name: value for name, value in work["sources"].items() if name not in NOT_CARRIED}
    return kept


def _rows(connection: sqlite3.Connection, sql: str) -> dict[str, list[sqlite3.Row]]:
    grouped: dict[str, list[sqlite3.Row]] = {}
    for row in connection.execute(sql):
        grouped.setdefault(row[0], []).append(row)
    return grouped


def read_composers(connection: sqlite3.Connection) -> dict[str, dict[str, Any]]:
    artists = _rows(connection, "SELECT * FROM composer_musicbrainz_artists ORDER BY composer_id, list_order")
    composers = {}
    for row in connection.execute("SELECT * FROM composers ORDER BY num"):
        biography = None
        if row["biography_text"] is not None:
            biography = {
                "text": row["biography_text"],
                "source_url": row["biography_source_url"],
                "revision_url": row["biography_revision_url"],
                "attribution": row["biography_attribution"],
                "license": row["biography_license"],
                "license_url": row["biography_license_url"],
                "modified": None if row["biography_modified"] is None else bool(row["biography_modified"]),
            }
        composers[row["id"]] = {
            "id": row["id"],
            "name": row["name"],
            "complete_name": row["complete_name"],
            "birth_year": row["birth_year"],
            "death_year": row["death_year"],
            "epoch": row["epoch"],
            "nationality": row["nationality"],
            "portrait": row["portrait_url"],
            "priority": bool(row["priority"]),
            "entries": row["entries"],
            "works": row["works"],
            "linked_works": row["linked_works"],
            "biography": biography,
            "wikidata_id": row["wikidata_id"],
            "name_variants": row["name_variants"].split("\n") if row["name_variants"] else None,
            "musicbrainz_artist_ids": [a["musicbrainz_artist_id"] for a in artists.get(row["id"], [])],
        }
    return composers


def _or_none(values: list[Any]) -> list[Any] | None:
    return values or None


def read_works(connection: sqlite3.Connection) -> dict[str, dict[str, Any]]:
    order = "ORDER BY work_id, list_order"
    instruments = _rows(connection, f"SELECT * FROM work_instruments {order}")
    solos = _rows(connection, f"SELECT * FROM work_solo_instruments {order}")
    references = _rows(connection, f"SELECT * FROM work_catalogue_references {order}")
    movements = _rows(connection, f"SELECT * FROM movements {order}")
    conflicts = _rows(connection, "SELECT * FROM work_conflicts ORDER BY work_id, conflict_order, value_order")
    exceptions = _rows(connection, "SELECT * FROM work_sources ORDER BY work_id, field")
    works = {}
    for row in connection.execute("SELECT * FROM works ORDER BY num"):
        work_id = row["id"]
        grouped_conflicts: dict[int, dict[str, Any]] = {}
        for value in conflicts.get(work_id, []):
            conflict = grouped_conflicts.setdefault(value["conflict_order"], {"field": value["field"], "values": []})
            conflict["values"].append({"value": json.loads(value["value"]), "source": value["source"]})
        work: dict[str, Any] = {
            "id": work_id,
            "composer_id": row["composer_id"],
            "title": row["title"],
            "subtitle": row["subtitle"],
            "genre": row["genre"],
            "popular": bool(row["popular"]),
            "recommended": bool(row["recommended"]),
            "redirect_to": row["redirect_to"],
            "form": row["form"],
            "key": None if row["key_tonic"] is None else {"tonic": row["key_tonic"], "mode": row["key_mode"]},
            "instruments": _or_none([{"name": i["name"], "source": i["source"]} for i in instruments.get(work_id, [])]),
            "solo_instruments": _or_none([s["name"] for s in solos.get(work_id, [])]),
            "catalogue_references": _or_none(
                [
                    {
                        "system": r["system"],
                        "label": r["label"],
                        "number": r["number"],
                        "sub_number": r["sub_number"],
                        "alternates": json.loads(r["alternates"]),
                        "display": r["display"],
                        "source": r["source"],
                    }
                    for r in references.get(work_id, [])
                ]
            ),
            "composition": None
            if row["composition_begin"] is None and row["composition_end"] is None
            else {"begin": row["composition_begin"], "end": row["composition_end"]},
            "movements": _or_none(
                [
                    {
                        "position": m["position"],
                        "title": m["title"],
                        "kind": m["kind"],
                        "musicbrainz_id": m["musicbrainz_id"],
                    }
                    for m in movements.get(work_id, [])
                ]
            ),
            "musicbrainz_id": row["musicbrainz_id"],
            "link_basis": row["link_basis"],
            "musicbrainz_type": row["musicbrainz_type"],
            "conflicts": _or_none([grouped_conflicts[n] for n in sorted(grouped_conflicts)]),
        }
        sources = {name: source for name, source in DEFAULT_SOURCES.items() if work[name] is not None}
        sources |= {e["field"]: e["source"] for e in exceptions.get(work_id, [])}
        work["sources"] = sources
        works[work_id] = work
    return works


def _compare(kind: str, expected: Mapping[str, Any], actual: Mapping[str, Any], result: CheckResult) -> None:
    if set(expected) != set(actual):
        result.error(f"{kind}_ids", f"{len(set(expected) ^ set(actual))} differ")
    for record_id in sorted(set(expected) & set(actual), key=int):
        if expected[record_id] != actual[record_id]:
            fields = sorted(k for k in expected[record_id] if expected[record_id][k] != actual[record_id].get(k))
            result.error(f"{kind}_mismatch", f"{record_id} {fields}")


def _check_meta(connection: sqlite3.Connection, export: ExportData, digest: str, result: CheckResult) -> None:
    meta = dict(connection.execute("SELECT key, value FROM meta").fetchall())
    if (
        meta.get("schema_version") != str(SCHEMA_VERSION)
        or connection.execute("PRAGMA user_version").fetchone()[0] != SCHEMA_VERSION
    ):
        result.error("schema_version", f"{meta.get('schema_version')} != {SCHEMA_VERSION}")
    if meta.get("export_version") != export.manifest["export_version"]:
        result.error("export_version", str(meta.get("export_version")))
    if not meta.get("content_digest") == export.manifest.get("content_digest") == digest:
        result.error("content_digest", "database, manifest and export files do not share one content digest")
    if json.loads(meta.get("default_sources", "{}")) != DEFAULT_SOURCES:
        result.error("default_sources", meta.get("default_sources", ""))


def _check_read_only(connection: sqlite3.Connection, result: CheckResult) -> None:
    try:
        connection.execute("INSERT INTO search_stop_words VALUES ('phony_write_probe')")
    except sqlite3.OperationalError:
        return
    connection.rollback()
    result.error("writable", "the database accepted a write in read-only mode")


def _check_search_tables(
    connection: sqlite3.Connection, export: ExportData, registry: Registry, result: CheckResult
) -> None:
    by_id = {w["id"]: w for w in export.works}
    expected = {
        row[0]: (
            by_id[row[0]]["title"],
            catalogue_tokens(by_id[row[0]]["catalogue_references"]),
            row[3],
            movement_tokens(by_id[row[0]]["movements"]),
        )
        for row in export.search_rows
    }
    actual = {
        str(num): (title, tokens, keywords, movements)
        for num, title, tokens, keywords, movements in connection.execute("SELECT * FROM work_search")
    }
    _compare("search_row", expected, actual, result)
    labels = {r["label"] for w in export.works for r in w["catalogue_references"] or []}
    if load_prefixes(connection) != catalogue_prefixes(registry, labels):
        result.error("catalogue_prefixes", "differ from the registry and the export labels")
    if load_stop_words(connection) != STOP_WORDS:
        result.error("stop_words", "differ from the schema list")


def check_installed(database: Path, ios: Path, result: CheckResult) -> None:
    built = file_digest(database)
    expected = expected_digest(ios)
    if expected is None:
        result.note("installed_catalogue_missing", f"no {ios / 'catalogue.sha256'}; run {FIX}")
        return
    if expected != built:
        result.error(
            "installed_catalogue_checksum", f"ios/catalogue.sha256 does not name the built database; run {FIX}"
        )
    installed = installed_database(ios)
    if not installed.exists():
        result.note("installed_catalogue_missing", f"no {installed}; run {FIX}")
    elif file_digest(installed) != built:
        result.error("installed_catalogue_copy", f"{installed} differs from the built database; run {FIX}")


def run_search_checks(connection: sqlite3.Connection, checks: list[SearchCheck]) -> list[SearchOutcome]:
    return [SearchOutcome(c, SEARCHERS[c.kind](connection, c.query, max(SHOWN_RESULTS, c.within))) for c in checks]


def check_catalogue(
    directory: Path, database: Path, registry: Registry, checks: list[SearchCheck]
) -> tuple[CheckResult, list[SearchOutcome]]:
    result = CheckResult()
    if not database.exists():
        result.error("missing_database", str(database))
        return result, []
    export = read_export(directory)
    connection = open_read_only(database)
    connection.row_factory = sqlite3.Row
    try:
        _check_read_only(connection, result)
        if connection.execute("PRAGMA quick_check").fetchone()[0] != "ok":
            result.error("quick_check", str(database))
        if connection.execute("PRAGMA foreign_key_check").fetchall():
            result.error("foreign_keys", str(database))
        _check_meta(connection, export, content_digest(directory), result)
        _compare("composer", {c["id"]: c for c in export.composers}, read_composers(connection), result)
        _compare("work", {w["id"]: carried_work(w) for w in export.works}, read_works(connection), result)
        redirects = {r["from"]: r for r in export.redirects}
        stored = {
            row["from_id"]: {
                "from": row["from_id"],
                "to": row["to_id"],
                "reason": row["reason"],
                "source": row["source"],
            }
            for row in connection.execute("SELECT * FROM redirects")
        }
        _compare("redirect", redirects, stored, result)
        _check_search_tables(connection, export, registry, result)
        connection.row_factory = None
        outcomes = run_search_checks(connection, checks)
    finally:
        connection.close()
    for outcome in outcomes:
        if not outcome.passed:
            result.error(
                "search_check", f"{outcome.check.query!r}: expected {outcome.check.expect}, got {outcome.results}"
            )
    return result, outcomes
