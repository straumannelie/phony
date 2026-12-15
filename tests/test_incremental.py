import gzip
import json
import shutil
from pathlib import Path
from typing import Any

from phony_data.catalogue import Registry
from phony_data.export.build import build_export
from phony_data.musicbrainz.cache import RICH_INCLUDES, new_page_path
from phony_data.musicbrainz.classify import classify_catalogue
from phony_data.musicbrainz.match import match_catalogue
from phony_data.musicbrainz.stage import classified_path, matched_path
from phony_data.normalize import normalize_work, partition_path
from phony_data.paths import Paths

REPO = Path(__file__).resolve().parent.parent
CONFIG_FILES = ("catalogue_systems.toml", "musicbrainz_series.toml", "priority_composers.toml")


def _write(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False), encoding="utf-8")


def _tree(root: Path, sample: dict[str, Any], registry: Registry) -> Paths:
    paths = Paths(root)
    paths.config.mkdir(parents=True)
    for name in CONFIG_FILES:
        shutil.copy(REPO / "config" / name, paths.config / name)
    composers = [{**c, "musicbrainz_artist_ids": [sample["artists"][c["id"]]]} for c in sample["composers"]]
    _write(paths.enriched_composers, composers)
    for composer in sample["composers"]:
        works = [
            normalize_work(w, composer, registry) for w in sample["openopus"] if w["composer_id"] == composer["id"]
        ]
        _write(partition_path(paths, composer["id"]), {"works": works})
    return paths


def _enrich(paths: Paths, sample: dict[str, Any], registry: Registry, composer_id: str) -> None:
    artist_id = sample["artists"][composer_id]
    raw = sample["musicbrainz"][composer_id]
    page = new_page_path(paths, RICH_INCLUDES, artist_id, 0)
    page.parent.mkdir(parents=True, exist_ok=True)
    body = {"works": raw, "work-count": len(raw), "work-offset": 0}
    page.write_bytes(gzip.compress(json.dumps(body).encode("utf-8"), mtime=0))
    classified = classify_catalogue({w["id"]: w for w in raw}, artist_id, composer_id, registry)
    _write(classified_path(paths, composer_id), {"works": classified})
    normalized = json.loads(partition_path(paths, composer_id).read_text(encoding="utf-8"))["works"]
    _write(matched_path(paths, composer_id), {"entries": match_catalogue(normalized, classified)})


def _snapshot(directory: Path) -> dict[str, Any]:
    composers = json.loads((directory / "composers.json").read_text(encoding="utf-8"))
    search = json.loads((directory / "search.json").read_text(encoding="utf-8"))
    return {
        "files": {p.name: p.read_bytes() for p in (directory / "works").iterdir()},
        "composers": {c["id"]: c for c in composers},
        "search": {row[0]: row for row in search["rows"]},
        "redirects": (directory / "redirects.json").read_bytes(),
    }


def _work_ids(snapshot: dict[str, Any]) -> dict[str, list[str]]:
    return {name: [w["id"] for w in json.loads(content)["works"]] for name, content in snapshot["files"].items()}


def test_enriching_one_more_composer_leaves_the_others_untouched(
    tmp_path: Path, matching_sample: dict[str, Any], registry: Registry
) -> None:
    paths = _tree(tmp_path, matching_sample, registry)
    _enrich(paths, matching_sample, registry, "196")
    first = build_export(paths, registry)
    before = _snapshot(first.directory)
    _enrich(paths, matching_sample, registry, "97")
    second = build_export(paths, registry)
    after = _snapshot(second.directory)

    assert before["files"].keys() == after["files"].keys()
    for name, content in before["files"].items():
        if name != "97.json":
            assert after["files"][name] == content, name
    assert after["files"]["97.json"] != before["files"]["97.json"]
    for composer_id, record in before["composers"].items():
        if composer_id != "97":
            assert after["composers"][composer_id] == record
    assert before["search"].keys() == after["search"].keys()
    for work_id, row in before["search"].items():
        if row[1] != "97":
            assert after["search"][work_id] == row
    assert before["redirects"] == after["redirects"]
    assert _work_ids(before) == _work_ids(after)
    assert first.counts["entries"] == second.counts["entries"]
    assert second.counts["linked"] > first.counts["linked"]
