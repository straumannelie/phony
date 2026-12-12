import re
from collections import Counter
from dataclasses import dataclass
from typing import Any, Literal

from phony_data.catalogue import CatalogueReference, Registry
from phony_data.musicbrainz.model import MusicBrainzWork, WorkLink, parse_work

CLASSIFIER_VERSION = "musicbrainz_classifier_1.1"
MAX_DEPTH = 3

type WorkClass = Literal["work", "part", "collection", "arrangement", "version", "noise"]
type PartType = Literal["movement", "act", "number", "section", "collection_item", "unknown"]
type ReferenceSource = Literal["title", "disambiguation", "alias"]

ARRANGER_ROLES = frozenset({"arranger", "instrument arranger", "orchestrator"})
VERSION_ROLES = frozenset({"reconstructed by", "revised by"})
EXCLUDING_CLASSES = frozenset({"arrangement", "noise"})

_CATCH_ALL = re.compile(r"catch[- ]?all", re.IGNORECASE)
_ARRANGEMENT_NOTE = re.compile(r"\barr\.|\barrang|\btranscri|\borch\.|\borchestrat", re.IGNORECASE)
_COMPLETION_NOTE = re.compile(
    r"\bcompl\.|\bcomplet(?:ed|ion)\b|\breconstr|\belaborat|\bedition\b|\bed\.\s|\bedited\b", re.IGNORECASE
)
_COMPLETED_BY = re.compile(
    r"\b(?:complet(?:ed|ion)|elaborated|reconstructed|reali[sz]ed|finished)\s+by\b", re.IGNORECASE
)
_FRAGMENT_NOTE = re.compile(r"\bfragment", re.IGNORECASE)
_DOUBTFUL_NOTE = re.compile(r"doubtful|spurious|attribut", re.IGNORECASE)
_LATIN = re.compile(r"[A-Za-zÀ-ɏ]")
_PARENTHETICAL = re.compile(r"\([^()]*\)|\[[^\[\]]*\]")
_ACT_WORDS = r"(?:Act|Akt|Atto|Acte|Aufzug)"
_TITLE_PART_TYPES: tuple[tuple[PartType, re.Pattern[str]], ...] = (
    ("number", re.compile(r":.*?(?:^|[\s,.(])(?:No|Nr|N)\.?\s*\d", re.IGNORECASE)),
    ("movement", re.compile(r":\s*(?:[IVXLC]+[a-z]?|\d+[a-z]?)\.(?:\s|$)")),
    ("act", re.compile(rf":\s*{_ACT_WORDS}\s+[IVX\d]+\.?\s*(?:$|:)", re.IGNORECASE)),
    (
        "section",
        re.compile(
            rf":\s*(?:{_ACT_WORDS}\s+[IVX\d]+\W+)?(?:Scene|Szene|Scena|Part|Teil|Parte|Partie)\b", re.IGNORECASE
        ),
    ),
    ("act", re.compile(rf":\s*{_ACT_WORDS}\b", re.IGNORECASE)),
)
_MB_KEY = re.compile(r"^(?P<tonic>[A-G](?:-flat|-sharp)?)(?:\s+(?P<mode>\w+))?$")


@dataclass(frozen=True, slots=True)
class Decision:
    work_class: WorkClass
    part_type: PartType | None
    evidence: tuple[str, ...]
    other_hand: bool | None


def _names(links: list[Any]) -> str:
    return ", ".join(sorted({link.artist_name for link in links}))


def _part_type(parents: list[WorkLink], title: str) -> tuple[PartType, str]:
    for parent in parents:
        attributes = set(parent.attributes)
        if "part of collection" in attributes:
            return "collection_item", "parent_attribute:part of collection"
        for attribute in ("movement", "act", "number"):
            if attribute in attributes:
                return attribute, f"parent_attribute:{attribute}"
    for part_type, pattern in _TITLE_PART_TYPES:
        if pattern.search(title):
            return part_type, f"title_structure:{part_type}"
    return "unknown", "no_part_signal"


def _derivations(work: MusicBrainzWork, link_type: str, known: frozenset[str]) -> list[WorkLink]:
    return [
        link
        for link in work.links(link_type, "backward")
        if link.work_id in known and not _CATCH_ALL.search(link.disambiguation)
    ]


def _completion_note(work: MusicBrainzWork) -> str | None:
    if _COMPLETION_NOTE.search(work.disambiguation):
        return "disambiguation:completion_or_edition"
    if _COMPLETED_BY.search(work.title) or any(_COMPLETION_NOTE.search(t) for t in _PARENTHETICAL.findall(work.title)):
        return "title:completion_or_edition"
    return None


def decide(
    work: MusicBrainzWork,
    artist_id: str,
    has_reference: bool,
    known: frozenset[str],
    arrangement_like: frozenset[str] = frozenset(),
) -> Decision:
    roles = work.artist_roles(artist_id)
    note = work.disambiguation
    if "composer" not in roles:
        if "previous attribution" in roles:
            return Decision("noise", None, ("previous_attribution_only",), True)
        if roles & ARRANGER_ROLES:
            return Decision("arrangement", None, ("artist_is_arranger_not_composer",), False)
        return Decision("noise", None, ("not_credited_as_composer",), True)
    if _CATCH_ALL.search(note):
        return Decision("noise", None, ("catch_all_entity",), None)
    co_composers = work.others("composer", artist_id)
    completion = _completion_note(work)
    if co_composers and not has_reference and not completion and not work.links("parts", "backward"):
        return Decision("noise", None, ("co_composed_without_reference",), True)
    if not _LATIN.search(work.title) and not has_reference:
        return Decision("noise", None, ("non_latin_title_without_reference",), None)
    shared = (f"co_composer:{_names(co_composers)}",) if co_composers else ()

    arrangers = [a for a in work.artists if a.type in ARRANGER_ROLES]
    own_signals = bool(arrangers) or bool(_ARRANGEMENT_NOTE.search(note))
    sources = known if own_signals else known - arrangement_like
    arrangement_evidence = [f"arrangement_of:{link.work_id}" for link in _derivations(work, "arrangement", sources)]
    arrangement_evidence += [
        f"orchestration_of:{link.work_id}" for link in _derivations(work, "orchestration", sources)
    ]
    if arrangers:
        arrangement_evidence.append(f"arranger:{_names(arrangers)}")
    if _ARRANGEMENT_NOTE.search(note):
        arrangement_evidence.append("disambiguation:arrangement")
    if arrangement_evidence:
        other_hand: bool | None = any(a.artist_id != artist_id for a in arrangers) if arrangers else None
        return Decision("arrangement", None, tuple(arrangement_evidence), other_hand)

    version_evidence = [f"revision_of:{link.work_id}" for link in _derivations(work, "revision of", known)]
    version_evidence += [f"other_version_of:{link.work_id}" for link in _derivations(work, "other version", known)]
    hands = [a for a in work.artists if a.type in VERSION_ROLES and a.artist_id != artist_id]
    if hands:
        version_evidence.append(f"edited_by:{_names(hands)}")
    if completion:
        version_evidence.append(completion)
    if version_evidence:
        by_other = bool(hands or co_composers or completion)
        return Decision("version", None, (*version_evidence, *shared), by_other)

    parents = work.links("parts", "backward")
    if parents:
        part_type, signal = _part_type(parents, work.title)
        return Decision("part", part_type, (f"parents:{len(parents)}", signal, *shared), False)
    children = work.links("parts", "forward")
    if not children:
        orphan_type, signal = _part_type([], work.title)
        if orphan_type != "unknown":
            return Decision("part", orphan_type, ("orphan_without_parent", signal, *shared), False)
    collected = [c for c in children if "part of collection" in c.attributes]
    if children and 2 * len(collected) >= len(children):
        return Decision("collection", None, (f"collection_children:{len(collected)}/{len(children)}", *shared), False)
    return Decision("work", None, ("top_level_composer_credit", *shared), False)


def parse_musicbrainz_key(value: str | None) -> dict[str, str | None] | None:
    if not value:
        return None
    match = _MB_KEY.match(value.strip())
    if not match:
        return {"tonic": None, "mode": None, "raw": value}
    mode = match.group("mode")
    return {"tonic": match.group("tonic"), "mode": mode if mode in {"major", "minor"} else None, "raw": value}


def _text_references(text: str, registry: Registry, composer_id: str) -> list[CatalogueReference]:
    outside = registry.parse(_PARENTHETICAL.sub(" ", text), composer_id)
    return outside or registry.parse(text, composer_id)


def _references(
    work: MusicBrainzWork, registry: Registry, composer_id: str
) -> tuple[list[CatalogueReference], ReferenceSource | None]:
    sources: tuple[tuple[ReferenceSource, tuple[str, ...]], ...] = (
        ("title", (work.title,)),
        ("disambiguation", (work.disambiguation,)),
        ("alias", tuple(a.name for a in work.aliases)),
    )
    for source, texts in sources:
        seen: dict[tuple[object, ...], CatalogueReference] = {}
        for text in texts:
            for reference in _text_references(text, registry, composer_id):
                key = (reference.system, reference.number, reference.alternates, reference.sub_number)
                seen.setdefault(key, reference)
        if seen:
            return list(seen.values()), source
    return [], None


def _composition(work: MusicBrainzWork, artist_id: str) -> dict[str, str | None] | None:
    for link in work.artists:
        if link.type == "composer" and link.artist_id == artist_id and (link.begin or link.end):
            return {"begin": link.begin, "end": link.end}
    return None


def _link_json(link: WorkLink) -> dict[str, object]:
    return {
        "id": link.work_id,
        "title": link.title,
        "attributes": list(link.attributes),
        "ordering_key": link.ordering_key,
    }


def _sorted_children(work: MusicBrainzWork) -> list[WorkLink]:
    return sorted(
        work.links("parts", "forward"),
        key=lambda c: (c.ordering_key is None, c.ordering_key or 0, c.title, c.work_id),
    )


def _ancestry(
    work_id: str, catalogue: dict[str, MusicBrainzWork], decisions: dict[str, Decision]
) -> tuple[int, set[str], bool]:
    depth = 0
    flags: set[str] = set()
    frontier = {work_id}
    visited = {work_id}
    while frontier:
        parents = {
            link.work_id
            for wid in frontier
            for link in catalogue[wid].links("parts", "backward")
            if link.work_id in catalogue
        } - visited
        if not parents:
            return depth, flags, False
        depth += 1
        if depth > MAX_DEPTH:
            return MAX_DEPTH, flags, True
        for parent in parents:
            decision = decisions[parent]
            if decision.work_class in EXCLUDING_CLASSES and decision.other_hand is not False:
                flags.add(f"ancestor_{decision.work_class}")
            if decision.work_class == "version" and decision.other_hand:
                flags.add("ancestor_version_by_other_hand")
        visited |= parents
        frontier = parents
    return depth, flags, False


def classify_catalogue(
    raw_works: dict[str, dict[str, Any]], artist_id: str, composer_id: str, registry: Registry
) -> list[dict[str, Any]]:
    catalogue = {wid: parse_work(raw) for wid, raw in raw_works.items()}
    references = {wid: _references(work, registry, composer_id) for wid, work in catalogue.items()}
    known = frozenset(catalogue)
    arrangement_like = frozenset(
        wid
        for wid, work in catalogue.items()
        if any(a.type in ARRANGER_ROLES for a in work.artists) or _ARRANGEMENT_NOTE.search(work.disambiguation)
    )
    decisions = {
        wid: decide(work, artist_id, bool(references[wid][0]), known, arrangement_like)
        for wid, work in catalogue.items()
    }
    records = []
    for wid in sorted(catalogue):
        work = catalogue[wid]
        decision = decisions[wid]
        depth, inherited, too_deep = _ancestry(wid, catalogue, decisions)
        parents = work.links("parts", "backward")
        records.append(
            {
                "id": wid,
                "title": work.title,
                "disambiguation": work.disambiguation,
                "type": work.type,
                "class": decision.work_class,
                "part_type": decision.part_type,
                "evidence": list(decision.evidence),
                "other_hand": decision.other_hand,
                "credited_as_composer": "composer" in work.artist_roles(artist_id),
                "co_composers": sorted({a.artist_name for a in work.others("composer", artist_id)}),
                "fragment": bool(_FRAGMENT_NOTE.search(work.disambiguation)),
                "doubtful_attribution": bool(_DOUBTFUL_NOTE.search(work.disambiguation)),
                "inherited_flags": sorted(inherited),
                "depth": depth,
                "depth_exceeded": too_deep,
                "parents": [{**_link_json(p), "in_catalogue": p.work_id in catalogue} for p in parents],
                "children": [{**_link_json(c), "in_catalogue": c.work_id in catalogue} for c in _sorted_children(work)],
                "related": sorted(
                    {f"{link.type}:{link.direction}:{link.work_id}" for link in work.works if link.type != "parts"}
                ),
                "key": parse_musicbrainz_key(work.key),
                "composition": _composition(work, artist_id),
                "catalogue_references": [r.to_json() for r in references[wid][0]],
                "reference_source": references[wid][1],
                "aliases": [a.to_json() for a in work.aliases],
            }
        )
    return records


def summarize(records: list[dict[str, Any]]) -> dict[str, Any]:
    classes = Counter(r["class"] for r in records)
    part_types = Counter(r["part_type"] for r in records if r["part_type"])
    return {
        "works": len(records),
        "classes": dict(sorted(classes.items())),
        "part_types": dict(sorted(part_types.items())),
        "multi_parent": sum(1 for r in records if len(r["parents"]) > 1),
        "missing_parents": sum(1 for r in records for p in r["parents"] if not p["in_catalogue"]),
        "max_depth": max((r["depth"] for r in records), default=0),
        "depth_exceeded": sum(1 for r in records if r["depth_exceeded"]),
        "with_key": sum(1 for r in records if r["key"]),
        "with_composition_date": sum(1 for r in records if r["composition"]),
        "with_catalogue_reference": sum(1 for r in records if r["catalogue_references"]),
    }
