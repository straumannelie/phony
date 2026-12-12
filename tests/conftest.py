import json
from pathlib import Path
from typing import Any

import pytest

from phony_data.catalogue import Registry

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
