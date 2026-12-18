import json
import sqlite3
from pathlib import Path
from typing import Any

import pytest

from phony_data.appdb.build import CatalogueError, build_catalogue, source_exceptions
from phony_data.appdb.check import check_catalogue, load_search_checks, open_read_only
from phony_data.appdb.schema import STOP_WORDS
from phony_data.appdb.search import (
    Term,
    catalogue_prefixes,
    catalogue_tokens,
    fts_expression,
    query_terms,
    search_composers,
    search_works,
)
from phony_data.catalogue import Registry
from phony_data.export.digest import content_digest
from phony_data.jsonio import write_compact_json, write_json

FIXTURES = Path(__file__).resolve().parent / "fixtures"
REPO = FIXTURES.parent.parent


@pytest.fixture(scope="module")
def sample() -> dict[str, Any]:
    data: dict[str, Any] = json.loads((FIXTURES / "appdb_sample.json").read_text(encoding="utf-8"))
    return data


def _write_export(directory: Path, sample: dict[str, Any]) -> Path:
    for composer in sample["composers"]:
        works = sample["works"].get(composer["id"], [])
        write_compact_json(
            directory / "works" / f"{composer['id']}.json", {"composer_id": composer["id"], "works": works}
        )
    write_compact_json(directory / "composers.json", sample["composers"])
    write_compact_json(directory / "redirects.json", sample["redirects"])
    write_compact_json(
        directory / "search.json", {"fields": ["id", "composer_id", "title", "text"], "rows": sample["search_rows"]}
    )
    write_json(directory / "manifest.json", {**sample["manifest"], "content_digest": content_digest(directory)})
    return directory


@pytest.fixture
def built(tmp_path: Path, sample: dict[str, Any], registry: Registry) -> tuple[Path, Path]:
    export = _write_export(tmp_path / "export", sample)
    database = build_catalogue(export, registry, tmp_path / "catalogue.sqlite").path
    return export, database


def test_queries_join_catalogue_prefixes_to_their_number(registry: Registry) -> None:
    prefixes = catalogue_prefixes(registry, ["K.", "Op.", "BWV"])
    assert prefixes["kv"] == ("k",)
    assert prefixes["opus"] == ("op",)
    assert prefixes["kk"] == ("k", "kk")
    assert query_terms("KV 466", prefixes, STOP_WORDS) == [Term(("k466", "kv 466"), exact=True)]
    assert query_terms("k.466", prefixes, STOP_WORDS) == [Term(("k466", "k 466"), exact=True)]
    assert query_terms("kv466", prefixes, STOP_WORDS) == [Term(("k466", "kv 466"), exact=True)]
    terms = query_terms("Op 64 Mendelssohn", prefixes, STOP_WORDS)
    assert fts_expression(terms) == '("op64" OR "op 64") AND "mendelssohn"*'
    assert [t.alternatives for t in query_terms("The Planets", prefixes, STOP_WORDS)] == [("planets",)]
    assert [t.alternatives[0] for t in query_terms("concerto in a minor", prefixes, STOP_WORDS)] == [
        "concerto",
        "in",
        "a",
        "minor",
    ]
    assert query_terms("Boléro", prefixes, STOP_WORDS) == [Term(("bolero",), exact=False)]
    assert query_terms("the", prefixes, STOP_WORDS) == []


def test_catalogue_tokens_glue_the_label_to_each_number(sample: dict[str, Any]) -> None:
    mozart = {w["id"]: w for w in sample["works"]["196"]}
    assert catalogue_tokens(mozart["23310"]["catalogue_references"]) == "k466"
    bach = {w["id"]: w for w in sample["works"]["87"]}
    assert catalogue_tokens(bach["9231"]["catalogue_references"]) == "bwv1007"
    assert catalogue_tokens(None) == ""


def test_only_sources_that_differ_from_the_default_are_stored(sample: dict[str, Any]) -> None:
    mahler = {w["id"]: w for w in sample["works"]["77"]}
    stored = {field for _, field, _ in source_exceptions(mahler["7272"])}
    assert stored == {"musicbrainz_id"}
    mozart = {w["id"]: w for w in sample["works"]["196"]}
    assert source_exceptions(mozart["23629"]) == []


def test_the_catalogue_round_trips_and_answers_the_search_checks(built: tuple[Path, Path], registry: Registry) -> None:
    export, database = built
    checks = load_search_checks(REPO / "config" / "search_checks.toml")
    result, outcomes = check_catalogue(export, database, registry, checks)
    assert dict(result.errors) == {}
    assert [o.check.query for o in outcomes if not o.passed] == []
    connection = open_read_only(database)
    assert search_works(connection, "kv 466")[:2] == ["23310", "11113"]
    assert search_composers(connection, "Tschaikowsky") == ["79"]
    assert connection.execute("SELECT count(*) FROM work_search WHERE num = 274").fetchone()[0] == 0
    assert connection.execute("SELECT redirect_to FROM works WHERE id = '274'").fetchone()[0] == "256"
    assert connection.execute(
        "SELECT biography_license, biography_revision_url IS NOT NULL FROM composers WHERE id = '104'"
    ).fetchone() == ("CC BY-SA 4.0", 1)
    assert connection.execute("SELECT count(*) FROM sqlite_master WHERE sql LIKE '%links%'").fetchone()[0] == 0
    titles = [
        t for (t,) in connection.execute("SELECT title FROM movements WHERE work_id = '23629' ORDER BY list_order")
    ]
    assert titles == ["I. Allegro", "II. Adagio", "III. Rondo. Allegro"]
    connection.close()


def test_the_catalogue_is_read_only(built: tuple[Path, Path]) -> None:
    _, database = built
    connection = open_read_only(database)
    with pytest.raises(sqlite3.OperationalError):
        connection.execute("UPDATE works SET title = 'x' WHERE id = '23310'")
    connection.close()


def test_the_check_reports_a_database_that_differs_from_the_export(
    built: tuple[Path, Path], registry: Registry
) -> None:
    export, database = built
    database.chmod(0o644)
    connection = sqlite3.connect(database)
    connection.execute("UPDATE works SET title = 'Piano Concerto no. 20' WHERE id = '23310'")
    connection.execute("DELETE FROM movements WHERE work_id = '23629' AND list_order = 3")
    connection.commit()
    connection.close()
    result, _ = check_catalogue(export, database, registry, [])
    assert sorted(result.errors["work_mismatch"]) == ["23310 ['title']", "23629 ['movements']"]


def test_an_export_edited_after_its_manifest_is_refused(
    tmp_path: Path, sample: dict[str, Any], registry: Registry
) -> None:
    export = _write_export(tmp_path / "export", sample)
    composers = json.loads((export / "composers.json").read_text(encoding="utf-8"))
    composers[0]["name"] = composers[0]["name"].upper()
    write_compact_json(export / "composers.json", composers)
    with pytest.raises(CatalogueError):
        build_catalogue(export, registry, tmp_path / "catalogue.sqlite")
