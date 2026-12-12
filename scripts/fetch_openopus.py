#!/usr/bin/env python3
"""Download the detailed Open Opus catalogue, with resumable raw caches."""
import argparse
import collections
import json
import re
import time
import unicodedata
from pathlib import Path
from urllib.parse import quote
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
BASE = "https://api.openopus.org"

def read(path):
    return json.loads(path.read_text(encoding="utf-8"))

def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    tmp.replace(path)

def checked(data, key):
    if str(data.get("status", {}).get("success")).lower() != "true":
        raise ValueError(f"Unsuccessful API response: {data.get('status')}")
    rows = data.get(key)
    if not isinstance(rows, list) or not rows:
        raise ValueError(f"Missing or empty {key}")
    if any(not isinstance(x, dict) for x in rows):
        raise ValueError(f"Invalid {key} entries")
    if int(data["status"]["rows"]) != len(rows):
        raise ValueError(f"Unexpected count for {key}")
    return data

def fetch(endpoint, path, key, refresh=False):
    if path.exists() and not refresh:
        try:
            return checked(read(path), key)
        except (ValueError, KeyError, TypeError):
            print(f"Invalid cache, downloading again: {path.name}")
    for attempt in range(3):
        try:
            time.sleep(0.5)
            request = Request(BASE + endpoint, headers={"User-Agent": "Phony-personal-catalogue/0.1"})
            with urlopen(request, timeout=30) as response:
                data = checked(json.load(response), key)
            write(path, data)
            return data
        except (OSError, ValueError, KeyError, TypeError) as exc:
            if attempt == 2:
                raise RuntimeError(f"{endpoint}: {exc}") from exc
            time.sleep(2 ** (attempt + 1))

def norm(text):
    return " ".join(unicodedata.normalize("NFKC", text).casefold().split())

def flatten(composer, payload):
    checked(payload, "works")
    cid = str(composer["id"])
    if str(payload["composer"]["id"]) != cid:
        raise ValueError(f"Composer mismatch for {cid}")
    works = []
    for w in payload["works"]:
        if not str(w.get("id") or "").strip() or not str(w.get("title") or "").strip():
            raise ValueError(f"Missing work ID/title for {cid}")
        works.append({
            **w,
            "id": str(w["id"]),
            "composer_id": cid,
        })
    ids = [w["id"] for w in works]
    if len(set(ids)) != len(ids):
        raise ValueError(f"Duplicate source work IDs for {cid}")
    return works

def make_report(composers, works, baseline, missing, failures, extra):
    by_title = collections.defaultdict(list)
    for w in works:
        by_title[(w["composer_id"], norm(w["title"]))].append(w)
    duplicates = [
        {"composer_id": cid, "title": group[0]["title"],
         "work_ids": [w["id"] for w in group]}
        for (cid, _), group in by_title.items() if len(group) > 1
    ]
    return {
        "baseline_composers": len(baseline),
        "baseline_works": sum(len(c["works"]) for c in baseline),
        "composers": len(composers),
        "works": len(works),
        "portraits_available": sum(bool(c.get("portrait")) for c in composers),
        "genres": dict(collections.Counter(w.get("genre") for w in works)),
        "missing_baseline_composers": missing,
        "additional_composers": extra,
        "failed_downloads": failures,
        "potential_duplicate_title_groups": duplicates,
    }

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh", action="store_true", help="Refresh all remote caches")
    parser.add_argument("--mozart-only", action="store_true", help="Test with existing Mozart files only")
    args = parser.parse_args()
    raw = ROOT / "data/raw"
    cache = raw / "openopus_detailed"
    out = ROOT / "data/processed"
    baseline = read(raw / "openopus.json")["composers"]
    failures = []
    composers = {}
    if args.mozart_only:
        comp = checked(read(raw / "mozart_composer.json"), "composers")["composers"][0]
        composers[str(comp["id"])] = comp
    else:
        epochs = sorted({c["epoch"] for c in baseline})
        for i, epoch in enumerate(epochs, 1):
            print(f"Epoch {i}/{len(epochs)}: {epoch}", flush=True)
            try:
                payload = fetch(f"/composer/list/epoch/{quote(epoch, safe='')}.json",
                                cache / f"epoch_{epoch}.json", "composers", args.refresh)
                for c in payload["composers"]:
                    cid = str(c["id"])
                    if cid in composers and composers[cid] != c:
                        raise ValueError(f"Conflicting composer records: {cid}")
                    composers[cid] = c
            except (RuntimeError, ValueError, KeyError, TypeError) as exc:
                failures.append({"epoch": epoch, "error": str(exc)})
    names = {norm(c["complete_name"]) for c in composers.values()}
    old_names = {norm(c["complete_name"]) for c in baseline}
    missing = sorted(old_names - names)
    extra = sorted(names - old_names)
    works = []
    seen = set()
    for i, (cid, c) in enumerate(sorted(composers.items(), key=lambda item: item[1]["complete_name"]), 1):
        print(f"[{i}/{len(composers)}] {c['complete_name']}", flush=True)
        try:
            if cid == "196" and (raw / "mozart_works.json").exists() and not args.refresh:
                payload = read(raw / "mozart_works.json")
            else:
                payload = fetch(f"/work/list/composer/{quote(cid, safe='')}/genre/all.json",
                                cache / f"works_{cid}.json", "works", args.refresh)
            rows = flatten(c, payload)
            ids = {w["id"] for w in rows}
            if ids & seen:
                raise ValueError(f"Work IDs reused across composers: {sorted(ids & seen)}")
            seen.update(ids)
            works.extend(rows)
        except (OSError, RuntimeError, ValueError, KeyError, TypeError) as exc:
            failures.append({"composer_id": cid, "error": str(exc)})
    report = make_report(list(composers.values()), works, baseline, missing, failures, extra)
    if args.mozart_only:
        write(out / "mozart_audit.json", report)
        print(f"Mozart test: {len(works)} works, {len(failures)} failures")
        return int(bool(failures))
    write(out / "catalog_audit.json", report)
    if failures or missing:
        print(f"Incomplete: {len(failures)} failures, {len(missing)} baseline composers missing.")
        print("See data/processed/catalog_audit.json. Re-run to resume from cache.")
        return 1
    write(out / "composers.json", list(composers.values()))
    write(out / "works.json", works)
    print(f"Complete: {len(composers)} composers, {len(works)} works.")
    print("Outputs: data/processed/composers.json, works.json, catalog_audit.json")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
