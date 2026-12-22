import json
import sqlite3
from pathlib import Path
from typing import Any

import pytest

from phony_data.appdb.build import CatalogueError, build_catalogue, source_exceptions
from phony_data.appdb.check import check_catalogue, load_search_checks, open_read_only
from phony_data.appdb.schema import STOP_WORDS
from phony_data.appdb.search import (
    NUMBER_LABELS,
    SYMPHONY,
    Term,
    allowed_edits,
    catalogue_prefixes,
    catalogue_tokens,
    closest_composers,
    composer_forms,
    composer_names_expression,
    edit_distance,
    fts_expression,
    movement_tokens,
    number_expression,
    query_terms,
    search_composers,
    search_works,
    whole_words_expression,
    work_order,
)
from phony_data.catalogue import Registry
from phony_data.jsonio import write_compact_json

REPO = Path(__file__).resolve().parent.parent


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


def test_a_bare_number_also_asks_for_a_work_numbered_or_opus_exactly_that(registry: Registry) -> None:
    prefixes = catalogue_prefixes(registry, ["Op."])
    terms = query_terms("Beethoven 5", prefixes, STOP_WORDS)
    assert fts_expression(terms) == '"beethoven" AND "5"*'
    assert number_expression(terms, NUMBER_LABELS) == '"beethoven" AND {title} : ("no 5" OR "op 5")'
    assert work_order(terms)[1] == (
        '"beethoven" AND {title} : ("no 5" OR "op 5")',
        '"beethoven" OR "5"',
        '"beethoven" AND "5"',
        '"beethoven" AND {title} : ("no 5")',
    )
    terms = query_terms("9 dvor", prefixes, STOP_WORDS)
    assert number_expression(terms, NUMBER_LABELS) == '{title} : ("no 9" OR "op 9") AND "dvor"*'
    for text in ("chopin op 28", "beethoven", "k525", "beethoven 5a"):
        order, ranking = work_order(query_terms(text, prefixes, STOP_WORDS))
        assert SYMPHONY not in order
        assert len(ranking) == 2


def test_works_rank_by_their_composer_then_whole_words(registry: Registry) -> None:
    prefixes = catalogue_prefixes(registry, ["Op."])
    terms = query_terms("Le Sacre", prefixes, STOP_WORDS)
    assert fts_expression(terms) == '"sacre"*'
    assert whole_words_expression(terms) == '"sacre"'
    terms = query_terms("op 64 mendelssohn", prefixes, STOP_WORDS)
    assert composer_names_expression(terms) == '"op64" OR "op 64" OR "mendelssohn"'
    assert work_order(terms)[0].startswith("found.partial, w.composer_id IN")


def test_movement_titles_are_folded_tokens_without_repeats() -> None:
    movements = [{"title": "III. Clair de lune"}, {"title": "IV. Passepied"}, {"title": "Clair de lune (reprise)"}]
    assert movement_tokens(movements) == "iii clair de lune iv passepied reprise"
    assert movement_tokens(None) == ""


def test_the_composer_fallback_allows_a_few_edits_by_word_length() -> None:
    assert edit_distance("tchaikowsky", "tchaikovsky") == 1
    assert edit_distance("tchaikowsky", "tschaikowsky") == 1
    assert edit_distance("", "bach") == 4
    assert [allowed_edits(word) for word in ("bah", "mozzart", "tchaikowsky")] == [0, 1, 2]
    tchaikovsky = ("79", composer_forms("Tchaikovsky", "Pyotr Ilyich Tchaikovsky", "Tschaikowsky\nPeter"), 1, 79)
    bach = ("87", composer_forms("Bach", "Johann Sebastian Bach", None), 1, 87)
    assert closest_composers(["tchaikowsky"], [bach, tchaikovsky]) == ["79"]
    assert closest_composers(["mozart", "tchaikowsky"], [tchaikovsky]) == []
    assert closest_composers(["piotr", "tchaikowsky"], [tchaikovsky]) == ["79"]
    assert closest_composers(["bahc"], [bach]) == []
    assert closest_composers([], [bach]) == []


def test_catalogue_tokens_glue_the_label_to_each_number(appdb_sample: dict[str, Any]) -> None:
    mozart = {w["id"]: w for w in appdb_sample["works"]["196"]}
    assert catalogue_tokens(mozart["23310"]["catalogue_references"]) == "k466"
    bach = {w["id"]: w for w in appdb_sample["works"]["87"]}
    assert catalogue_tokens(bach["9231"]["catalogue_references"]) == "bwv1007"
    assert catalogue_tokens(None) == ""


def test_only_sources_that_differ_from_the_default_are_stored(appdb_sample: dict[str, Any]) -> None:
    mahler = {w["id"]: w for w in appdb_sample["works"]["77"]}
    stored = {field for _, field, _ in source_exceptions(mahler["7272"])}
    assert stored == {"musicbrainz_id"}
    mozart = {w["id"]: w for w in appdb_sample["works"]["196"]}
    assert source_exceptions(mozart["23629"]) == []


def test_the_catalogue_round_trips_and_answers_the_search_checks(
    built_catalogue: tuple[Path, Path], registry: Registry
) -> None:
    export, database = built_catalogue
    checks = load_search_checks(REPO / "config" / "search_checks.toml")
    result, outcomes = check_catalogue(export, database, registry, checks)
    assert dict(result.errors) == {}
    assert [o.check.query for o in outcomes if not o.passed] == []
    connection = open_read_only(database)
    assert search_works(connection, "kv 466")[:2] == ["23310", "11113"]
    assert search_composers(connection, "Tschaikowsky") == ["79"]
    assert search_composers(connection, "tchaikowsky") == ["79"]
    assert search_composers(connection, "xyzzyq") == []
    assert search_works(connection, "debussy clair de lune") == ["13297"]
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


def test_the_catalogue_is_read_only(built_catalogue: tuple[Path, Path]) -> None:
    _, database = built_catalogue
    connection = open_read_only(database)
    with pytest.raises(sqlite3.OperationalError):
        connection.execute("UPDATE works SET title = 'x' WHERE id = '23310'")
    connection.close()


def test_the_check_reports_a_database_that_differs_from_the_export(
    built_catalogue: tuple[Path, Path], registry: Registry
) -> None:
    export, database = built_catalogue
    database.chmod(0o644)
    connection = sqlite3.connect(database)
    connection.execute("UPDATE works SET title = 'Piano Concerto no. 20' WHERE id = '23310'")
    connection.execute("DELETE FROM movements WHERE work_id = '23629' AND list_order = 3")
    connection.commit()
    connection.close()
    result, _ = check_catalogue(export, database, registry, [])
    assert sorted(result.errors["work_mismatch"]) == ["23310 ['title']", "23629 ['movements']"]


def test_an_export_edited_after_its_manifest_is_refused(
    tmp_path: Path, built_catalogue: tuple[Path, Path], registry: Registry
) -> None:
    export, _ = built_catalogue
    composers = json.loads((export / "composers.json").read_text(encoding="utf-8"))
    composers[0]["name"] = composers[0]["name"].upper()
    write_compact_json(export / "composers.json", composers)
    with pytest.raises(CatalogueError):
        build_catalogue(export, registry, tmp_path / "catalogue.sqlite")
