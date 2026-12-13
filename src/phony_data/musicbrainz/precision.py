import math
import random
from collections import Counter, defaultdict
from collections.abc import Iterable, Mapping, Sequence
from typing import Any

from phony_data.musicbrainz import match

CONFIDENCE = 0.95
MAX_ERROR_RATE = 0.02
PACKET_SIZE = 12
SHARED_LIMIT = 8
ALIAS_LIMIT = 5
NONE_LABEL = "none"
UNSURE_LABEL = "unsure"


def binomial_cdf(errors: int, trials: int, rate: float) -> float:
    return sum(math.comb(trials, k) * rate**k * (1 - rate) ** (trials - k) for k in range(errors + 1))


def upper_bound(errors: int, trials: int, confidence: float = CONFIDENCE) -> float:
    if trials == 0 or errors >= trials:
        return 1.0
    low, high = errors / trials, 1.0
    for _ in range(80):
        middle = (low + high) / 2
        if binomial_cdf(errors, trials, middle) > 1 - confidence:
            low = middle
        else:
            high = middle
    return high


def allocate(sizes: Mapping[str, int], total: int, minimum: int) -> dict[str, int]:
    shares = {name: min(size, minimum) for name, size in sizes.items()}
    spare = {name: size - shares[name] for name, size in sizes.items()}
    left = max(0, total - sum(shares.values()))
    pool = sum(spare.values())
    if pool == 0 or left == 0:
        return shares
    exact = {name: min(spare[name], left * spare[name] / pool) for name in sizes}
    for name, value in exact.items():
        shares[name] += math.floor(value)
    remainder = left - sum(math.floor(v) for v in exact.values())
    for name in sorted(exact, key=lambda n: (math.floor(exact[n]) - exact[n], n)):
        if remainder <= 0:
            break
        if shares[name] < sizes[name]:
            shares[name] += 1
            remainder -= 1
    return shares


def stratum(record: Mapping[str, Any]) -> str:
    return str(record["tier_name"])


def draw(records: Iterable[Mapping[str, Any]], total: int, minimum: int, seed: int) -> list[Mapping[str, Any]]:
    strata: dict[str, list[Mapping[str, Any]]] = defaultdict(list)
    for record in records:
        if record["status"] == "matched":
            strata[stratum(record)].append(record)
    shares = allocate({name: len(items) for name, items in strata.items()}, total, minimum)
    generator = random.Random(seed)
    chosen: list[Mapping[str, Any]] = []
    for name in sorted(strata):
        items = sorted(strata[name], key=lambda r: (int(r["composer_id"]), int(r["openopus_id"])))
        chosen.extend(generator.sample(items, shares[name]))
    return sorted(chosen, key=lambda r: (int(r["composer_id"]), int(r["openopus_id"])))


def candidates(entry: match.Entry, targets: Sequence[match.Target], chosen: str | None) -> list[match.Target]:
    scored = sorted(targets, key=lambda t: (-match.similarity(entry, t), t.id))
    shared = [t for t in scored if match.shares_reference(entry, t)][:SHARED_LIMIT]
    picked = {t.id: t for t in shared}
    for target in scored:
        if len(picked) >= PACKET_SIZE:
            break
        picked.setdefault(target.id, target)
    if chosen and chosen not in picked:
        extra = next(t for t in targets if t.id == chosen)
        picked.pop(next(reversed(picked)))
        picked[chosen] = extra
    return list(picked.values())


def relation_text(related: str, titles: Mapping[str, str]) -> str:
    kind, direction, target = related.rsplit(":", 2)
    title = titles.get(target, target)
    return f"{kind} of: {title}" if direction == "backward" else f"has {kind}: {title}"


def describe(record: Mapping[str, Any], titles: Mapping[str, str]) -> dict[str, Any]:
    return {
        "id": record["id"],
        "title": record["title"],
        "disambiguation": record["disambiguation"] or None,
        "type": record["type"],
        "aliases": [a["name"] for a in record["aliases"][:ALIAS_LIMIT]],
        "parents": [{"id": p["id"], "title": p["title"]} for p in record["parents"]],
        "children": len(record["children"]),
        "relations": sorted(relation_text(str(r), titles) for r in record["related"]),
        "credited_as_composer": record["credited_as_composer"],
        "co_composers": record["co_composers"],
    }


def packet(
    normalized: Mapping[str, Any],
    composer_name: str,
    chosen: str | None,
    classified: Sequence[Mapping[str, Any]],
    seed: int,
) -> dict[str, Any]:
    entry = match.entry_from_normalized(normalized)
    targets = [match.target_from_classified(r) for r in classified]
    by_id = {str(r["id"]): r for r in classified}
    titles = {key: str(r["title"]) for key, r in by_id.items()}
    pool = [describe(by_id[t.id], titles) for t in candidates(entry, targets, chosen)]
    random.Random(f"{seed}:{entry.id}").shuffle(pool)
    return {
        "openopus_id": entry.id,
        "composer": composer_name,
        "title": normalized["title"],
        "subtitle": normalized.get("subtitle"),
        "candidates": pool,
    }


def score(sample: Iterable[Mapping[str, Any]], labels: Mapping[str, Mapping[str, Any]]) -> dict[str, Any]:
    tally: dict[str, Counter[str]] = defaultdict(Counter)
    errors: list[dict[str, Any]] = []
    for record in sample:
        label = labels.get(str(record["openopus_id"]))
        verdict = "unlabelled"
        if label is not None:
            answer = label["label"]
            if answer == UNSURE_LABEL:
                verdict = "unsure"
            elif answer == record["musicbrainz_id"]:
                verdict = "correct"
            else:
                verdict = "error"
                errors.append(
                    {
                        "composer_id": record["composer_id"],
                        "openopus_id": record["openopus_id"],
                        "tier_name": record["tier_name"],
                        "matched": record["musicbrainz_id"],
                        "gold": answer,
                        "evidence": label.get("evidence"),
                    }
                )
        tally[stratum(record)][verdict] += 1
        tally["all"][verdict] += 1
    strata = {}
    for name, counts in sorted(tally.items()):
        judged = counts["correct"] + counts["error"]
        bound = upper_bound(counts["error"], judged)
        strata[name] = {
            **{key: counts[key] for key in ("correct", "error", "unsure", "unlabelled")},
            "upper_bound": round(bound, 4),
            "accepted": judged > 0 and bound <= MAX_ERROR_RATE,
        }
    return {"confidence": CONFIDENCE, "max_error_rate": MAX_ERROR_RATE, "strata": strata, "errors": errors}
