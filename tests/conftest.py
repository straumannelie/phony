import json
from pathlib import Path
from typing import Any

import pytest

from phony_data.appdb.build import build_catalogue
from phony_data.catalogue import Registry
from phony_data.export.digest import content_digest
from phony_data.jsonio import write_compact_json, write_json

REPO = Path(__file__).resolve().parent.parent
FIXTURES = Path(__file__).resolve().parent / "fixtures"


@pytest.fixture(scope="session")
def registry() -> Registry:
    return Registry.load(REPO / "config" / "catalogue_systems.toml")


@pytest.fixture(scope="session")
def openopus_sample() -> dict[str, Any]:
    data: dict[str, Any] = json.loads((FIXTURES / "openopus_sample.json").read_text(encoding="utf-8"))
    return data


@pytest.fixture(scope="session")
def musicbrainz_sample() -> dict[str, Any]:
    data: dict[str, Any] = json.loads((FIXTURES / "musicbrainz_sample.json").read_text(encoding="utf-8"))
    return data


@pytest.fixture(scope="session")
def matching_sample() -> dict[str, Any]:
    data: dict[str, Any] = json.loads((FIXTURES / "matching_sample.json").read_text(encoding="utf-8"))
    return data


@pytest.fixture(scope="session")
def appdb_sample() -> dict[str, Any]:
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
def built_catalogue(tmp_path: Path, appdb_sample: dict[str, Any], registry: Registry) -> tuple[Path, Path]:
    export = _write_export(tmp_path / "export", appdb_sample)
    database = build_catalogue(export, registry, tmp_path / "catalogue.sqlite").path
    return export, database
