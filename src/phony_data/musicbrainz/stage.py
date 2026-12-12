from dataclasses import dataclass
from pathlib import Path
from typing import Any

from phony_data.catalogue import Registry
from phony_data.composers import ComposerIdentity
from phony_data.jsonio import digest_json, read_json, write_json
from phony_data.musicbrainz import match
from phony_data.musicbrainz.cache import BASE_INCLUDES, load_cached
from phony_data.musicbrainz.classify import CLASSIFIER_VERSION, classify_catalogue, summarize
from phony_data.normalize import partition_path
from phony_data.paths import Paths

CLASSIFY_MODULES = ("musicbrainz/classify.py", "musicbrainz/model.py", "catalogue.py", "text.py")
MATCH_MODULES = (
    "musicbrainz/match.py",
    "catalogue.py",
    "text.py",
    "rules/forms.py",
    "rules/instruments.py",
    "rules/keys.py",
)


def code_digest(modules: tuple[str, ...]) -> str:
    package = Path(__file__).resolve().parent.parent
    return digest_json({name: (package / name).read_text(encoding="utf-8") for name in modules})


def classified_path(paths: Paths, composer_id: str) -> Path:
    return paths.stage("musicbrainz") / "classified" / f"{composer_id}.json"


@dataclass(frozen=True, slots=True)
class StageResult:
    composer_id: str
    status: str
    summary: dict[str, Any] | None


def classify_composer(paths: Paths, registry: Registry, identity: ComposerIdentity, force: bool = False) -> StageResult:
    cached = load_cached(paths, identity.artist_id, BASE_INCLUDES)
    if cached is None:
        return StageResult(identity.composer_id, "no_cache", None)
    if not cached.complete:
        return StageResult(identity.composer_id, "incomplete_cache", None)
    digest = digest_json(
        {
            "version": CLASSIFIER_VERSION,
            "code": code_digest(CLASSIFY_MODULES),
            "registry": registry.composer_digest(identity.composer_id),
            "artist_id": identity.artist_id,
            "works": digest_json(cached.works),
        }
    )
    target = classified_path(paths, identity.composer_id)
    if not force and target.exists() and read_json(target).get("inputs_digest") == digest:
        return StageResult(identity.composer_id, "unchanged", read_json(target)["summary"])
    records = classify_catalogue(cached.works, identity.artist_id, identity.composer_id, registry)
    summary = summarize(records)
    write_json(
        target,
        {
            "stage": "classify",
            "classifier_version": CLASSIFIER_VERSION,
            "inputs_digest": digest,
            "composer_id": identity.composer_id,
            "artist_id": identity.artist_id,
            "cache": {"includes": list(cached.includes), "pages": cached.pages, "work_count": cached.work_count},
            "summary": summary,
            "works": records,
        },
    )
    return StageResult(identity.composer_id, "written", summary)


def load_classified(paths: Paths, composer_id: str) -> dict[str, Any] | None:
    target = classified_path(paths, composer_id)
    return read_json(target) if target.exists() else None


def matched_path(paths: Paths, composer_id: str) -> Path:
    return paths.stage("musicbrainz") / "matched" / f"{composer_id}.json"


def match_composer(paths: Paths, composer_id: str, force: bool = False) -> StageResult:
    normalized_file = partition_path(paths, composer_id)
    classified = load_classified(paths, composer_id)
    if classified is None or not normalized_file.exists():
        return StageResult(composer_id, "missing_inputs", None)
    normalized = read_json(normalized_file)
    digest = digest_json(
        {
            "version": match.MATCHER_VERSION,
            "code": code_digest(MATCH_MODULES),
            "normalized": normalized["inputs_digest"],
            "classified": classified["inputs_digest"],
        }
    )
    target = matched_path(paths, composer_id)
    if not force and target.exists() and read_json(target).get("inputs_digest") == digest:
        return StageResult(composer_id, "unchanged", read_json(target)["summary"])
    records = match.match_catalogue(normalized["works"], classified["works"])
    summary = match.summarize(records)
    write_json(
        target,
        {
            "stage": "match",
            "matcher_version": match.MATCHER_VERSION,
            "inputs_digest": digest,
            "composer_id": composer_id,
            "artist_id": classified["artist_id"],
            "summary": summary,
            "entries": records,
        },
    )
    return StageResult(composer_id, "written", summary)
