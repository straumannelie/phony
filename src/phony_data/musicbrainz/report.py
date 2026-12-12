from collections import Counter
from collections.abc import Iterable
from pathlib import Path
from typing import Any

from phony_data.jsonio import read_json

BASELINE_UNIQUE = "unique_exact_candidate"


def _baseline(path: Path) -> dict[str, dict[str, Any]]:
    if not path.exists():
        return {}
    return {str(r["openopus_id"]): r for r in read_json(path)}


def _baseline_target(record: dict[str, Any]) -> str | None:
    if record["status"] != BASELINE_UNIQUE:
        return None
    return str(record["candidates"][0]["musicbrainz_id"])


def compare_baseline(entries: Iterable[dict[str, Any]], baseline: dict[str, dict[str, Any]]) -> dict[str, Any]:
    counts: Counter[str] = Counter()
    disagreements = []
    for entry in entries:
        record = baseline.get(entry["openopus_id"])
        if record is None:
            continue
        counts[f"v1_{record['status']}"] += 1
        counts[f"v2_{entry['status']}"] += 1
        previous = _baseline_target(record)
        if previous is None:
            continue
        if entry["musicbrainz_id"] == previous:
            counts["same_target"] += 1
            continue
        counts["different_or_withheld"] += 1
        disagreements.append(
            {
                "openopus_id": entry["openopus_id"],
                "title": entry["title"],
                "v1_target": previous,
                "v1_title": record["candidates"][0]["title"],
                "v2_status": entry["status"],
                "v2_target": entry["musicbrainz_id"],
                "v2_title": entry["target"]["title"] if entry["target"] else None,
                "v2_flags": entry["flags"],
            }
        )
    return {"counts": dict(sorted(counts.items())), "disagreements": disagreements}


def build(matched: dict[str, dict[str, Any]], names: dict[str, str], baseline_path: Path) -> dict[str, Any]:
    entries = [e for document in matched.values() for e in document["entries"]]
    review: dict[str, list[dict[str, Any]]] = {}
    for entry in entries:
        if not entry["review"]:
            continue
        reason = next((f for f in entry["flags"]), entry["status"])
        review.setdefault(reason, []).append(
            {
                "openopus_id": entry["openopus_id"],
                "title": entry["title"],
                "status": entry["status"],
                "flags": entry["flags"],
                "target": entry["target"]["title"] if entry["target"] else None,
                "candidates": [c["title"] for c in entry["candidates"][:4]],
            }
        )
    totals: Counter[str] = Counter(e["status"] for e in entries)
    return {
        "composers": {
            cid: {"name": names.get(cid, cid), **document["summary"]} for cid, document in sorted(matched.items())
        },
        "totals": {"entries": len(entries), **dict(sorted(totals.items()))},
        "baseline": compare_baseline(entries, _baseline(baseline_path)),
        "review": dict(sorted(review.items())),
    }


def render_markdown(report: dict[str, Any]) -> str:
    lines = [
        "# Matching report",
        "",
        "| Composer | Entries | Matched | Ambiguous | Unmatched | Review |",
        "|---|---|---|---|---|---|",
    ]
    for summary in report["composers"].values():
        status = summary["status"]
        lines.append(
            f"| {summary['name']} | {summary['entries']} | {status.get('matched', 0)} | "
            f"{status.get('ambiguous', 0)} | {status.get('unmatched', 0)} | {summary['review']} |"
        )
    totals = report["totals"]
    lines += [
        "",
        f"Total: {totals['entries']} entries, {totals.get('matched', 0)} matched, "
        f"{totals.get('ambiguous', 0)} ambiguous, {totals.get('unmatched', 0)} unmatched.",
        "",
        "## Matched by tier",
        "",
    ]
    for cid, summary in report["composers"].items():
        lines.append(
            f"- {summary['name']} ({cid}): {summary['matched_by_tier']}; target classes {summary['target_class']}"
        )
    baseline = report["baseline"]
    lines += ["", "## Comparison with the v1 baseline", "", f"Counts: {baseline['counts']}", ""]
    for item in baseline["disagreements"]:
        lines.append(
            f"- {item['openopus_id']} {item['title']}: v1 `{item['v1_title']}`; "
            f"v2 {item['v2_status']} `{item['v2_title']}` {item['v2_flags']}"
        )
    lines += ["", "## Review list", ""]
    for reason, items in report["review"].items():
        lines += [f"### {reason} ({len(items)})", ""]
        for item in items:
            proposal = f" → `{item['target']}`" if item["target"] else ""
            candidates = "; ".join(item["candidates"])
            lines.append(f"- {item['openopus_id']} {item['title']}{proposal} {item['flags']} — {candidates}")
        lines.append("")
    return "\n".join(lines) + "\n"
