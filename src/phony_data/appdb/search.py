import re
import sqlite3
from collections import defaultdict
from collections.abc import Collection, Iterable, Mapping, Sequence
from dataclasses import dataclass
from typing import Any

from phony_data.catalogue import Registry
from phony_data.text import fold

GLUED = re.compile(r"([a-z]+)(\d[a-z0-9]*)")
NUMBER = re.compile(r"[0-9]+")
NUMBER_LABELS = ("no", "op")
WORK_WEIGHTS = (10.0, 10.0, 1.0)
COMPOSER_WEIGHTS = (10.0, 5.0, 1.0)

PLAIN_WORK_ORDER = "(w.popular OR w.recommended) DESC, bm25(works_fts, ?, ?, ?), w.num"
NUMBERED_WORK_ORDER = (
    "w.num IN (SELECT rowid FROM works_fts WHERE works_fts MATCH ?) DESC, (w.popular OR w.recommended) DESC, "
    "w.num IN (SELECT rowid FROM works_fts WHERE works_fts MATCH ?) DESC, w.form IS 'Symphony' DESC, "
    "bm25(works_fts, ?, ?, ?), w.num"
)

type Prefixes = Mapping[str, tuple[str, ...]]


@dataclass(frozen=True, slots=True)
class Term:
    alternatives: tuple[str, ...]
    exact: bool


def squash(value: str) -> str:
    return "".join(fold(value).casefold().split())


def catalogue_prefixes(registry: Registry, labels: Iterable[str]) -> dict[str, tuple[str, ...]]:
    found: dict[str, set[str]] = defaultdict(set)
    for system in registry.systems:
        canonical = squash(system.label)
        for prefix in (system.label, *system.prefixes):
            found[squash(prefix)].add(canonical)
    for label in labels:
        found[squash(label)].add(squash(label))
    return {prefix: tuple(sorted(found[prefix])) for prefix in sorted(found) if prefix}


def catalogue_tokens(references: Sequence[Mapping[str, Any]] | None) -> str:
    tokens = [
        squash(reference["label"]) + squash(number)
        for reference in references or []
        for number in (reference["number"], *reference["alternates"])
    ]
    return " ".join(dict.fromkeys(tokens))


def _split_glued(tokens: Iterable[str], prefixes: Prefixes) -> list[str]:
    split: list[str] = []
    for token in tokens:
        glued = GLUED.fullmatch(token)
        split += [glued[1], glued[2]] if glued and glued[1] in prefixes else [token]
    return split


def query_terms(text: str, prefixes: Prefixes, stop_words: Collection[str]) -> list[Term]:
    tokens = _split_glued(fold(text).casefold().split(), prefixes)
    terms: list[Term] = []
    index = 0
    while index < len(tokens):
        token = tokens[index]
        following = tokens[index + 1] if index + 1 < len(tokens) else ""
        if token in prefixes and following[:1].isdigit():
            glued = tuple(f"{canonical}{following}" for canonical in prefixes[token])
            terms.append(Term((*glued, f"{token} {following}"), exact=True))
            index += 2
            continue
        if token not in stop_words:
            terms.append(Term((token,), exact=False))
        index += 1
    return terms


def _is_number(term: Term) -> bool:
    return not term.exact and NUMBER.fullmatch(term.alternatives[0]) is not None


def _match(term: Term, last: bool) -> str:
    wildcard = "*" if last and not term.exact else ""
    quoted = [f'"{alternative}"{wildcard}' for alternative in term.alternatives]
    return quoted[0] if len(quoted) == 1 else f"({' OR '.join(quoted)})"


def fts_expression(terms: Sequence[Term]) -> str:
    return " AND ".join(_match(term, index == len(terms) - 1) for index, term in enumerate(terms))


def number_expression(terms: Sequence[Term], labels: Sequence[str]) -> str | None:
    if not any(_is_number(term) for term in terms):
        return None
    parts = [
        "{title} : (" + " OR ".join(f'"{label} {term.alternatives[0]}"' for label in labels) + ")"
        if _is_number(term)
        else _match(term, index == len(terms) - 1)
        for index, term in enumerate(terms)
    ]
    return " AND ".join(parts)


def load_prefixes(connection: sqlite3.Connection) -> dict[str, tuple[str, ...]]:
    found: dict[str, list[str]] = defaultdict(list)
    for prefix, canonical in connection.execute("SELECT prefix, canonical FROM catalogue_prefixes ORDER BY 1, 2"):
        found[prefix].append(canonical)
    return {prefix: tuple(canonicals) for prefix, canonicals in found.items()}


def load_stop_words(connection: sqlite3.Connection) -> frozenset[str]:
    return frozenset(word for (word,) in connection.execute("SELECT word FROM search_stop_words"))


def _terms(connection: sqlite3.Connection, text: str) -> list[Term]:
    return query_terms(text, load_prefixes(connection), load_stop_words(connection))


def _expression(connection: sqlite3.Connection, text: str) -> str | None:
    terms = _terms(connection, text)
    return fts_expression(terms) if terms else None


def work_order(terms: Sequence[Term]) -> tuple[str, tuple[str, ...]]:
    numbered = number_expression(terms, NUMBER_LABELS)
    titled = number_expression(terms, NUMBER_LABELS[:1])
    if numbered is None or titled is None:
        return PLAIN_WORK_ORDER, ()
    return NUMBERED_WORK_ORDER, (numbered, titled)


def search_works(connection: sqlite3.Connection, text: str, limit: int = 20) -> list[str]:
    terms = _terms(connection, text)
    if not terms:
        return []
    order, ranking = work_order(terms)
    rows = connection.execute(
        "SELECT w.id FROM works_fts JOIN works AS w ON w.num = works_fts.rowid WHERE works_fts MATCH ? "
        f"ORDER BY {order} LIMIT ?",
        (fts_expression(terms), *ranking, *WORK_WEIGHTS, limit),
    )
    return [work_id for (work_id,) in rows]


def search_composers(connection: sqlite3.Connection, text: str, limit: int = 20) -> list[str]:
    expression = _expression(connection, text)
    if expression is None:
        return []
    rows = connection.execute(
        "SELECT c.id FROM composers_fts JOIN composers AS c ON c.num = composers_fts.rowid "
        "WHERE composers_fts MATCH ? ORDER BY c.priority DESC, bm25(composers_fts, ?, ?, ?), c.num LIMIT ?",
        (expression, *COMPOSER_WEIGHTS, limit),
    )
    return [composer_id for (composer_id,) in rows]
