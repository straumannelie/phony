import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from phony_data.catalogue import Registry
from phony_data.jsonio import digest_json, read_json, write_json
from phony_data.openopus import OpenOpusCatalogue, SourceComposer, SourceWork
from phony_data.paths import Paths
from phony_data.rules.forms import classify_form, work_number
from phony_data.rules.instruments import (
    SEARCH_ALIASES,
    combine,
    concertant_form,
    ensemble_convention,
    instruments_in,
    solo_instruments,
)
from phony_data.rules.keys import parse_key
from phony_data.text import clean, fold, soft_fold

RULES_VERSION = "openopus_text_rules_v2.2"

FORM_SEARCH_ALIASES: dict[str, str] = {
    "Symphony": "symphonie",
    "Sonata": "sonate",
    "Quartet": "quatuor",
    "Quintet": "quintette",
    "Overture": "ouverture",
    "Mass": "messe",
    "Song": "lied chanson",
    "Waltz": "valse",
    "Prelude": "prelude",
    "Fugue": "fugue",
    "Concerto": "concert",
}

_DESCRIPTIVE_REFERENCE = re.compile(r"\b(?:based on|arrangement of|after|transcription of)\b")

type Record = dict[str, Any]


def _flag(value: object) -> bool:
    return value in ("1", 1, True)


def normalize_composer(composer: SourceComposer, work_count: int) -> Record:
    birth, death = composer.get("birth"), composer.get("death")
    return {
        **composer,
        "birth_year": int(birth[:4]) if birth else None,
        "death_year": int(death[:4]) if death else None,
        "catalogue_count": work_count,
    }


def normalize_work(work: SourceWork, composer: SourceComposer, registry: Registry) -> Record:
    title = clean(work["title"])
    subtitle = clean(work.get("subtitle"))
    searchterms = clean(work.get("searchterms"))
    folded_title, folded_subtitle = fold(title), fold(subtitle)
    description = _DESCRIPTIVE_REFERENCE.split(folded_subtitle)[0]
    soft_description = _DESCRIPTIVE_REFERENCE.split(soft_fold(subtitle))[0]
    form = classify_form(soft_fold(title), soft_description)
    text_instruments = instruments_in(f"{folded_title} {description}")
    ensemble, conventional = ensemble_convention(folded_title, composer["epoch"])
    instruments = combine(text_instruments, conventional)
    solos = solo_instruments(folded_title, description, concertant_form(folded_title, description))
    key_result = parse_key(title)
    references = registry.parse(title, composer["id"])
    key_words = []
    if key_result.key:
        key_words = [key_result.key.tonic.replace("-", " "), key_result.key.mode or ""]
    search_parts = [
        composer["complete_name"],
        composer["name"],
        title,
        subtitle,
        searchterms,
        form or "",
        *key_words,
        *(i.name for i in instruments),
        *(SEARCH_ALIASES[i.name] for i in instruments if i.name in SEARCH_ALIASES),
        FORM_SEARCH_ALIASES.get(form or "", ""),
        *(f"{r.label} {r.number}" for r in references),
        *(re.sub(r"\W", "", f"{r.label}{r.number}") for r in references),
    ]
    return {
        "id": work["id"],
        "composer_id": work["composer_id"],
        "title": title,
        "source_title": work["title"],
        "subtitle": subtitle,
        "searchterms": searchterms,
        "genre": work["genre"],
        "popular": _flag(work.get("popular")),
        "recommended": _flag(work.get("recommended")),
        "form": form,
        "instruments": [i.to_json() for i in instruments],
        "ensemble": ensemble,
        "solo_instruments": solos,
        "key": key_result.key.to_json() if key_result.key else None,
        "key_rejected": key_result.rejected,
        "work_number": work_number(title),
        "catalogue_references": [r.to_json() for r in references],
        "search_text": fold(" ".join(search_parts)),
        "rules_version": RULES_VERSION,
    }


@dataclass(frozen=True, slots=True)
class NormalizeOutcome:
    written: list[str]
    skipped: list[str]


def partition_path(paths: Paths, composer_id: str) -> Path:
    return paths.stage("normalized") / "composers" / f"{composer_id}.json"


RULE_MODULES = ("normalize.py", "text.py", "catalogue.py", "rules/forms.py", "rules/instruments.py", "rules/keys.py")


def rules_code_digest() -> str:
    package = Path(__file__).parent
    return digest_json({name: (package / name).read_text(encoding="utf-8") for name in RULE_MODULES})


def inputs_digest(composer: SourceComposer, works: list[SourceWork], registry: Registry) -> str:
    return digest_json(
        {
            "rules_version": RULES_VERSION,
            "rules_code": rules_code_digest(),
            "registry": registry.composer_digest(composer["id"]),
            "composer": composer,
            "works": works,
        }
    )


def normalize_composer_partition(
    paths: Paths, catalogue: OpenOpusCatalogue, registry: Registry, composer_id: str, force: bool = False
) -> bool:
    composer = catalogue.composers[composer_id]
    works = catalogue.works_by_composer[composer_id]
    digest = inputs_digest(composer, works, registry)
    target = partition_path(paths, composer_id)
    if not force and target.exists() and read_json(target).get("inputs_digest") == digest:
        return False
    write_json(
        target,
        {
            "stage": "normalize",
            "rules_version": RULES_VERSION,
            "registry_version": registry.version,
            "inputs_digest": digest,
            "composer": normalize_composer(composer, len(works)),
            "works": [normalize_work(w, composer, registry) for w in works],
        },
    )
    return True


def run(
    paths: Paths,
    catalogue: OpenOpusCatalogue,
    registry: Registry,
    composer_ids: list[str] | None = None,
    force: bool = False,
) -> NormalizeOutcome:
    written: list[str] = []
    skipped: list[str] = []
    for composer_id in composer_ids or sorted(catalogue.composers, key=int):
        changed = normalize_composer_partition(paths, catalogue, registry, composer_id, force)
        (written if changed else skipped).append(composer_id)
    return NormalizeOutcome(written, skipped)


def load_partitions(paths: Paths) -> dict[str, Record]:
    directory = paths.stage("normalized") / "composers"
    return {p.stem: read_json(p) for p in sorted(directory.glob("*.json"), key=lambda p: int(p.stem))}
