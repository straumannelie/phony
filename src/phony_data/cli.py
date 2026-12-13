import argparse
from collections.abc import Callable, Sequence
from datetime import UTC, datetime

from phony_data import compare, normalize
from phony_data.catalogue import Registry
from phony_data.composers import load_identities
from phony_data.config import load_priority
from phony_data.jsonio import read_json, write_json
from phony_data.musicbrainz import fetch
from phony_data.musicbrainz import report as musicbrainz_report
from phony_data.musicbrainz import stage as musicbrainz_stage
from phony_data.musicbrainz.cache import BASE_INCLUDES, signature_directory
from phony_data.musicbrainz.client import Client, load_contact
from phony_data.openopus import load_catalogue
from phony_data.paths import Paths

type Handler = Callable[[argparse.Namespace, Paths], int]


def _normalize(args: argparse.Namespace, paths: Paths) -> int:
    registry = Registry.load(paths.catalogue_registry)
    catalogue = load_catalogue(paths)
    outcome = normalize.run(paths, catalogue, registry, args.composer or None, args.force)
    print(f"normalize: {len(outcome.written)} written, {len(outcome.skipped)} unchanged")
    return 0


def _compare_normalization(args: argparse.Namespace, paths: Paths) -> int:
    priority = load_priority(paths.priority_composers)
    result = compare.compare(paths, normalize.load_partitions(paths), priority)
    reports = paths.stage("reports")
    write_json(reports / "normalization_comparison.json", result)
    (reports / "normalization_comparison.md").write_text(compare.render_markdown(result), encoding="utf-8")
    print(f"Wrote {reports / 'normalization_comparison.md'}")
    return 0


def _classify(args: argparse.Namespace, paths: Paths) -> int:
    registry = Registry.load(paths.catalogue_registry)
    identities = load_identities(paths)
    priority = load_priority(paths.priority_composers)
    selected = args.composer or list(priority.composer_ids)
    for composer_id in selected:
        result = musicbrainz_stage.classify_composer(paths, registry, identities[composer_id], args.force)
        if result.status in {"written", "unchanged"} and result.summary:
            print(f"classify {composer_id}: {result.status} {result.summary['classes']}")
        elif args.composer:
            print(f"classify {composer_id}: {result.status}")
    return 0


def _match(args: argparse.Namespace, paths: Paths) -> int:
    priority = load_priority(paths.priority_composers)
    selected = args.composer or list(priority.composer_ids)
    for composer_id in selected:
        result = musicbrainz_stage.match_composer(paths, composer_id, args.force)
        if result.status in {"written", "unchanged"} and result.summary:
            print(f"match {composer_id}: {result.status} {result.summary['status']}")
        elif args.composer:
            print(f"match {composer_id}: {result.status}")
    return 0


def _report_matching(args: argparse.Namespace, paths: Paths) -> int:
    identities = load_identities(paths)
    matched = {}
    for path in sorted((paths.stage("musicbrainz") / "matched").glob("*.json"), key=lambda p: int(p.stem)):
        if not args.composer or path.stem in args.composer:
            matched[path.stem] = read_json(path)
    names = {cid: identities[cid].name for cid in matched if cid in identities}
    report = musicbrainz_report.build(matched, names, paths.data / "musicbrainz" / "pilot" / "match_candidates.json")
    reports = paths.stage("reports")
    write_json(reports / "matching.json", report)
    (reports / "matching.md").write_text(musicbrainz_report.render_markdown(report), encoding="utf-8")
    print(f"Wrote {reports / 'matching.md'}: {report['totals']}")
    return 0


def _includes(args: argparse.Namespace) -> tuple[str, ...]:
    return (*BASE_INCLUDES, *(args.include or []))


def _client(paths: Paths) -> Client:
    return Client(load_contact(paths.root), paths.stage("logs") / "musicbrainz_requests.jsonl")


def _size(args: argparse.Namespace, paths: Paths) -> int:
    identities = load_identities(paths)
    includes = _includes(args)
    client = _client(paths)
    target = paths.stage("musicbrainz") / "sizing" / f"{signature_directory(includes)}.json"
    recorded = read_json(target) if target.exists() else {}
    for composer_id in args.composer:
        identity = identities[composer_id]
        sizing = fetch.size(client, identity.artist_id, includes)
        recorded[composer_id] = {
            "name": identity.name,
            "artist_id": identity.artist_id,
            "work_count": sizing.work_count,
            "pages": sizing.pages,
            "checked_at": datetime.now(UTC).isoformat(timespec="seconds"),
        }
        print(f"size {composer_id} {identity.name}: {sizing.work_count} works, {sizing.pages} pages")
    write_json(target, dict(sorted(recorded.items(), key=lambda item: int(item[0]))))
    return 0


def _fetch(args: argparse.Namespace, paths: Paths) -> int:
    identities = load_identities(paths)
    includes = _includes(args)
    client = _client(paths)
    for composer_id in args.composer:
        identity = identities[composer_id]
        result = fetch.fetch_catalogue(client, paths, identity.artist_id, includes)
        print(
            f"fetch {composer_id} {identity.name}: {result.status}, {result.distinct_works}/{result.work_count} works, "
            f"{result.pages_written} pages written, {result.requests} requests"
        )
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="phony-data", description="Phony data pipeline")
    commands = parser.add_subparsers(dest="command", required=True)
    command = commands.add_parser("normalize", help="Normalization v2 of the Open Opus catalogue")
    command.add_argument("--composer", action="append", help="Open Opus composer ID (repeatable)")
    command.add_argument("--force", action="store_true", help="Rewrite even if inputs are unchanged")
    command.set_defaults(handler=_normalize)
    command = commands.add_parser("classify", help="Classify cached MusicBrainz works per composer")
    command.add_argument("--composer", action="append", help="Open Opus composer ID (repeatable)")
    command.add_argument("--force", action="store_true", help="Rewrite even if inputs are unchanged")
    command.set_defaults(handler=_classify)
    command = commands.add_parser("match", help="Match Open Opus entries to classified MusicBrainz works")
    command.add_argument("--composer", action="append", help="Open Opus composer ID (repeatable)")
    command.add_argument("--force", action="store_true", help="Rewrite even if inputs are unchanged")
    command.set_defaults(handler=_match)
    command = commands.add_parser("report-matching", help="Matching report with baseline comparison and review list")
    command.add_argument("--composer", action="append", help="Open Opus composer ID (repeatable)")
    command.set_defaults(handler=_report_matching)
    for name, handler, text in (
        ("size", _size, "Count a composer's MusicBrainz works with one request each"),
        ("fetch", _fetch, "Download a composer's MusicBrainz works into the raw cache (resumable)"),
    ):
        command = commands.add_parser(name, help=text)
        command.add_argument("--composer", action="append", required=True, help="Open Opus composer ID (repeatable)")
        command.add_argument("--include", action="append", help="Extra MusicBrainz include, e.g. url-rels")
        command.set_defaults(handler=handler)
    command = commands.add_parser("compare-normalization", help="Compare normalization v1 and v2")
    command.set_defaults(handler=_compare_normalization)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    handler: Handler = args.handler
    return handler(args, Paths.discover())
