import random
from collections import Counter, defaultdict
from collections.abc import Callable, Iterable
from typing import Any

from phony_data.config import PriorityList
from phony_data.jsonio import read_json
from phony_data.normalize import Record
from phony_data.paths import Paths

type Predicate = Callable[[Record], bool]

V1_FIELDS: dict[str, Predicate] = {
    "form": lambda w: w["form"] is not None,
    "instruments": lambda w: bool(w["instruments"]),
    "solo_instruments": lambda w: bool(w["solo_instruments"]),
    "key": lambda w: w["key"] is not None,
    "work_number": lambda w: w["work_number"] is not None,
    "catalogue_references": lambda w: bool(w["catalogue_references"]),
}

V2_FIELDS: dict[str, Predicate] = {
    "form": lambda w: w["form"] is not None,
    "instruments": lambda w: any(i["provenance"] != "ensemble_convention" for i in w["instruments"]),
    "instruments_with_convention": lambda w: bool(w["instruments"]),
    "solo_instruments": lambda w: bool(w["solo_instruments"]),
    "key": lambda w: w["key"] is not None,
    "key_with_mode": lambda w: w["key"] is not None and w["key"]["mode"] is not None,
    "work_number": lambda w: w["work_number"] is not None,
    "catalogue_references": lambda w: bool(w["catalogue_references"]),
    "verified_catalogue_references": lambda w: any(r["verified"] for r in w["catalogue_references"]),
}


def _coverage(works: list[Record], fields: dict[str, Predicate]) -> dict[str, dict[str, float | int]]:
    total = len(works)
    result: dict[str, dict[str, float | int]] = {}
    for name, predicate in fields.items():
        count = sum(1 for w in works if predicate(w))
        result[name] = {"count": count, "percent": round(100 * count / total, 1) if total else 0.0}
    return result


def _segments(works: Iterable[Record], priority: PriorityList, epochs: dict[str, str]) -> dict[str, list[Record]]:
    groups: dict[str, list[Record]] = defaultdict(list)
    for work in works:
        groups["all"].append(work)
        groups["priority_55" if work["composer_id"] in priority else "other_165"].append(work)
        groups[f"epoch:{epochs[work['composer_id']]}"].append(work)
    return dict(groups)


def _display(field: str, work: Record, version: str) -> Any:
    value = work[field]
    if field == "catalogue_references":
        return (
            [r["raw"] for r in value]
            if version == "v1"
            else [f"{r['system']}:{r['number']}" + (f" no.{r['sub_number']}" if r["sub_number"] else "") for r in value]
        )
    if field == "instruments" and version == "v2":
        return [i["name"] + ("*" if i["provenance"] == "ensemble_convention" else "") for i in value]
    if field == "key" and version == "v2" and value is not None:
        return f"{value['tonic']} {value['mode'] or '(no mode)'}"
    return value


def _comparable(field: str, work: Record, version: str) -> Any:
    value = work[field]
    if field == "catalogue_references":
        return sorted(r["raw"] for r in value)
    if field == "instruments" and version == "v2":
        return [i["name"] for i in value if i["provenance"] != "ensemble_convention"]
    if field == "key" and version == "v2" and value is not None:
        tonic = value["tonic"].replace("-", " ")
        return f"{tonic} {value['mode']}" if value["mode"] else None
    return value


def compare(
    paths: Paths,
    partitions: dict[str, Record],
    priority: PriorityList,
    seed: int = 20261213,
    samples_per_field: int = 12,
) -> dict[str, Any]:
    v1: dict[str, Record] = {w["id"]: w for w in read_json(paths.normalized_v1_works)}
    v2: dict[str, Record] = {w["id"]: w for p in partitions.values() for w in p["works"]}
    if set(v1) != set(v2):
        raise ValueError("v1 and v2 do not cover the same work IDs")
    epochs = {cid: p["composer"]["epoch"] for cid, p in partitions.items()}
    v1_segments = _segments(v1.values(), priority, epochs)
    v2_segments = _segments(v2.values(), priority, epochs)
    coverage = {
        segment: {
            "entries": len(v2_segments[segment]),
            "v1": _coverage(v1_segments[segment], V1_FIELDS),
            "v2": _coverage(v2_segments[segment], V2_FIELDS),
        }
        for segment in sorted(v2_segments, key=lambda s: (s.startswith("epoch:"), s))
    }
    rng = random.Random(seed)
    changes: dict[str, dict[str, Any]] = {}
    for field in ("form", "instruments", "solo_instruments", "key", "work_number", "catalogue_references"):
        changed = sorted(
            (wid for wid in v2 if _comparable(field, v1[wid], "v1") != _comparable(field, v2[wid], "v2")),
            key=int,
        )
        picked = sorted(rng.sample(changed, min(samples_per_field, len(changed))), key=int)
        changes[field] = {
            "changed_entries": len(changed),
            "samples": [
                {
                    "id": wid,
                    "composer_id": v2[wid]["composer_id"],
                    "title": v2[wid]["title"],
                    "v1": _display(field, v1[wid], "v1"),
                    "v2": _display(field, v2[wid], "v2"),
                }
                for wid in picked
            ],
        }
    systems = Counter(r["system"] for w in v2.values() for r in w["catalogue_references"])
    unverified = Counter(r["system"] for w in v2.values() for r in w["catalogue_references"] if not r["verified"])
    return {
        "coverage": coverage,
        "changes": changes,
        "references_by_system": dict(systems.most_common()),
        "unverified_references_by_system": dict(unverified.most_common()),
        "key_rejections": dict(Counter(w["key_rejected"] for w in v2.values() if w["key_rejected"])),
        "ensembles": dict(Counter(w["ensemble"] for w in v2.values() if w["ensemble"])),
        "forms_v2": dict(Counter(w["form"] or "Unclassified" for w in v2.values()).most_common()),
    }


def render_markdown(result: dict[str, Any]) -> str:
    fields = ["form", "instruments", "solo_instruments", "key", "work_number", "catalogue_references"]
    lines = ["# Normalization v1 to v2", "", "## Coverage (% of entries)", ""]
    lines.append("| Segment | Entries | " + " | ".join(f"{f} v1→v2" for f in fields) + " |")
    lines.append("| --- | ---: | " + " | ".join("---" for _ in fields) + " |")
    for segment, data in result["coverage"].items():
        cells = [f"{data['v1'][f]['percent']} → {data['v2'][f]['percent']}" for f in fields]
        lines.append(f"| {segment} | {data['entries']} | " + " | ".join(cells) + " |")
    overall = result["coverage"]["all"]["v2"]
    lines += [
        "",
        "Additional v2 fields (all entries): "
        f"key with mode {overall['key_with_mode']['percent']}%, "
        f"instruments including ensemble convention {overall['instruments_with_convention']['percent']}%, "
        f"verified catalogue references {overall['verified_catalogue_references']['percent']}%.",
        "",
    ]
    lines += ["## Changed values (samples)", ""]
    for field, data in result["changes"].items():
        lines.append(f"### {field}: {data['changed_entries']} entries changed")
        lines.append("")
        for sample in data["samples"]:
            lines.append(
                f"- {sample['id']} ({sample['composer_id']}) {sample['title']}: `{sample['v1']}` → `{sample['v2']}`"
            )
        lines.append("")
    return "\n".join(lines) + "\n"
