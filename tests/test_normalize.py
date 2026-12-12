import json
from pathlib import Path
from typing import Any

from phony_data import normalize
from phony_data.catalogue import Registry
from phony_data.openopus import load_catalogue
from phony_data.paths import Paths

REPO = Path(__file__).resolve().parent.parent


def _workspace(tmp_path: Path, sample: dict[str, Any]) -> Paths:
    (tmp_path / "config").mkdir()
    for name in ("catalogue_systems.toml", "priority_composers.toml"):
        (tmp_path / "config" / name).write_text((REPO / "config" / name).read_text(encoding="utf-8"), encoding="utf-8")
    processed = tmp_path / "data" / "processed"
    processed.mkdir(parents=True)
    (processed / "composers.json").write_text(json.dumps(sample["composers"]), encoding="utf-8")
    (processed / "works.json").write_text(json.dumps(sample["works"]), encoding="utf-8")
    return Paths(tmp_path)


def _work(sample: dict[str, Any], work_id: str) -> dict[str, Any]:
    work: dict[str, Any] = next(w for w in sample["works"] if w["id"] == work_id)
    return work


def _composer(sample: dict[str, Any], composer_id: str) -> dict[str, Any]:
    composer: dict[str, Any] = next(c for c in sample["composers"] if c["id"] == composer_id)
    return composer


def test_helm_numbers_are_scoped_to_cpe_bach(registry: Registry, openopus_sample: dict[str, Any]) -> None:
    record = normalize.normalize_work(_work(openopus_sample, "22951"), _composer(openopus_sample, "192"), registry)  # type: ignore[arg-type]
    assert [r["system"] for r in record["catalogue_references"]] == ["wotquenne_cpe", "helm"]


def test_source_title_keeps_stray_whitespace(registry: Registry, openopus_sample: dict[str, Any]) -> None:
    work = _work(openopus_sample, "19549")
    record = normalize.normalize_work(work, _composer(openopus_sample, work["composer_id"]), registry)  # type: ignore[arg-type]
    assert record["source_title"] == "Symphony no. 3 "
    assert record["title"] == "Symphony no. 3"


def test_tonic_without_mode_keeps_null_mode(registry: Registry, openopus_sample: dict[str, Any]) -> None:
    record = normalize.normalize_work(_work(openopus_sample, "2188"), _composer(openopus_sample, "27"), registry)  # type: ignore[arg-type]
    assert record["key"] == {"tonic": "G", "mode": None, "raw": "in G"}


def test_convention_instruments_carry_their_own_provenance(registry: Registry, openopus_sample: dict[str, Any]) -> None:
    record = normalize.normalize_work(_work(openopus_sample, "23085"), _composer(openopus_sample, "195"), registry)  # type: ignore[arg-type]
    assert record["instruments"] == [
        {"name": "Piano", "provenance": "openopus_text_rule_v2"},
        {"name": "Violin", "provenance": "ensemble_convention"},
        {"name": "Cello", "provenance": "ensemble_convention"},
    ]


def test_search_text_supports_product_queries(registry: Registry, openopus_sample: dict[str, Any]) -> None:
    record = normalize.normalize_work(_work(openopus_sample, "23238"), _composer(openopus_sample, "196"), registry)  # type: ignore[arg-type]
    assert "k80" in record["search_text"].split()


def test_stage_is_partitioned_idempotent_and_skips_unchanged(tmp_path: Path, openopus_sample: dict[str, Any]) -> None:
    paths = _workspace(tmp_path, openopus_sample)
    registry = Registry.load(paths.catalogue_registry)
    catalogue = load_catalogue(paths)
    first = normalize.run(paths, catalogue, registry)
    assert len(first.written) == len(openopus_sample["composers"])
    snapshot = {p.name: p.read_bytes() for p in (paths.stage("normalized") / "composers").iterdir()}
    second = normalize.run(paths, catalogue, registry)
    assert second.written == []
    forced = normalize.run(paths, catalogue, registry, force=True)
    assert len(forced.written) == len(snapshot)
    assert {p.name: p.read_bytes() for p in (paths.stage("normalized") / "composers").iterdir()} == snapshot
