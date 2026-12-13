import dataclasses
import re
from collections import Counter, defaultdict
from collections.abc import Callable, Iterable, Mapping
from dataclasses import dataclass, field
from difflib import SequenceMatcher
from itertools import combinations
from typing import Any, Literal

from phony_data.catalogue import CatalogueReference
from phony_data.rules.forms import classify_form
from phony_data.rules.instruments import instruments_in
from phony_data.rules.keys import parse_key
from phony_data.text import fold, soft_fold

MATCHER_VERSION = "musicbrainz_matcher_1.1"
SIMILARITY_THRESHOLD = 0.92
SIMILARITY_MARGIN = 0.1
TIEBREAK_SIMILARITY = 0.5
TIEBREAK_MARGIN = 0.2
DUPLICATE_SIMILARITY = 0.9
TITLE_CONTAINMENT = 0.5

type EntryKind = Literal["whole", "item", "excerpt"]
type Status = Literal["matched", "ambiguous", "unmatched"]
type KeyPair = tuple[str, str | None]

TIERS = {
    1: "catalogue_reference",
    2: "number_within_catalogue",
    3: "form_ordinal_scoring",
    4: "form_key_scoring",
    5: "title_similarity",
}
REVIEW_FLAGS = frozenset(
    {
        "duplicate_landing",
        "title_mismatch",
        "key_conflict",
        "form_differs",
        "instrument_conflict",
        "reference_unconfirmed",
    }
)

_DERIVED = re.compile(r"\barr(?:\.|anged|angement)|\btranscri|\borchestrat|\bcompleted\b|\bcompl\.", re.IGNORECASE)
_ORDINAL = re.compile(r"\b(?:no|nr|n)\.?\s*(\d+[a-z]?)\b", re.IGNORECASE)
_ITEM_NUMBER = re.compile(r"^\W*(?:no|nr|n)\.?\s*(\d+[a-z]?)\b", re.IGNORECASE)
_SCORING = re.compile(r",?\s+for\s+[^\"“”(]*?(?=,\s*[\"“”']|\s*\(|$)", re.IGNORECASE)
_KEY_TAIL = re.compile(r"\s+in\s+[a-h]\b.*$")
_SCORING_WORDS = re.compile(r"[a-z]+")
_SCORING_STOPWORDS = frozenset({"a", "and", "for", "or", "the", "with"})
_SCORING_SYNONYMS = {"chorus": "choir", "choru": "choir", "chor": "choir", "coro": "choir"}
_FORMER_NUMBER = re.compile(r"\bformer(?:ly)?\s+(?:BWV\s+)?(\d+[a-z]?)\b", re.IGNORECASE)
_RENUMBERED_SYSTEM = "bwv"
_PARENTHETICAL = re.compile(r"\([^()]*\)|\[[^\[\]]*\]")
_DERIVATION_WORDS = re.compile(r"\b(?:from|after|on|arr|arranged|arrangement|transcri\w*|based|suite)\b", re.IGNORECASE)
_EXCLUDING_FLAGS = frozenset({"ancestor_arrangement", "ancestor_noise", "ancestor_version_by_other_hand"})
_ORIGINAL_EVIDENCE = re.compile(r"^(?:revision_of|other_version_of):(.+)$")
_DERIVED_EVIDENCE = re.compile(r"^(?:arrangement_of|orchestration_of|revision_of|other_version_of):(.+)$")
_OTHER_HAND_VETOES = frozenset({"arrangement", "version_by_other_hand", *_EXCLUDING_FLAGS - {"ancestor_noise"}})
_KEYBOARDS = frozenset({"Piano", "Harpsichord", "Clavichord", "Keyboard", "Organ"})
_STOPWORDS = frozenset(
    {
        "a",
        "an",
        "and",
        "de",
        "der",
        "des",
        "di",
        "die",
        "du",
        "e",
        "en",
        "et",
        "for",
        "in",
        "la",
        "le",
        "les",
        "no",
        "of",
        "op",
        "the",
        "und",
        "major",
        "minor",
        "flat",
        "sharp",
    }
)
_PARTS_FOR_KIND: dict[EntryKind, frozenset[str]] = {
    "whole": frozenset({"collection_item"}),
    "item": frozenset({"collection_item", "number", "unknown"}),
    "excerpt": frozenset({"movement", "act", "number", "section", "collection_item", "unknown"}),
}


def _without_references(text: str, references: Iterable[CatalogueReference]) -> str:
    for reference in references:
        text = text.replace(reference.raw, " ")
    return text


def _head(text: str) -> str:
    return text.split(":", 1)[0]


def ordinal(title: str, references: Iterable[CatalogueReference]) -> str | None:
    match = _ORDINAL.search(_head(_without_references(title, references)))
    return match.group(1).lower() if match else None


def _distinctive(variant: str) -> bool:
    return len(variant.split()) >= 2 or (bool(variant) and classify_form(variant) is None)


def name_variants(text: str, references: Iterable[CatalogueReference]) -> tuple[str, ...]:
    base = _without_references(text, references)
    variants = [base, _SCORING.sub("", base), _PARENTHETICAL.sub(" ", base)]
    head, _, rest = base.partition(",")
    if rest.strip() and not _DERIVATION_WORDS.search(rest):
        variants.append(head)
    folded = [fold(v) for v in variants]
    return tuple(dict.fromkeys([folded[0], *(v for v in folded[1:] if _distinctive(v))]))


def _singular(word: str) -> str:
    return word[:-1] if len(word) > 3 and word.endswith("s") and not word.endswith("ss") else word


def scoring(text: str, references: Iterable[CatalogueReference] = ()) -> frozenset[str] | None:
    match = _SCORING.search(_head(_without_references(text, references)))
    if not match:
        return None
    clause = _KEY_TAIL.sub("", fold(match.group(0)))
    singular = (_singular(w) for w in _SCORING_WORDS.findall(clause))
    words = {_SCORING_SYNONYMS.get(w, w) for w in singular} - _SCORING_STOPWORDS
    return frozenset(words) or None


def _target_scoring(title: str, disambiguation: str, references: Iterable[CatalogueReference]) -> frozenset[str] | None:
    if fold(disambiguation).startswith("for "):
        return scoring(f" {disambiguation}")
    return scoring(title, references)


def renumbered(references: tuple[CatalogueReference, ...], disambiguation: str) -> tuple[CatalogueReference, ...]:
    match = _FORMER_NUMBER.search(disambiguation)
    if not match or "attributed" in disambiguation.lower():
        return references
    return tuple(
        dataclasses.replace(r, number=match.group(1), alternates=(), sub_number=None)
        if r.system == _RENUMBERED_SYSTEM
        else r
        for r in references
    )


def _tokens(text: str) -> set[str]:
    return {t for t in text.split() if t not in _STOPWORDS and len(t) > 1}


def _key_pair(value: Mapping[str, Any] | None) -> KeyPair | None:
    if not value or not value.get("tonic"):
        return None
    return str(value["tonic"]), value.get("mode")


@dataclass(frozen=True, slots=True)
class Entry:
    id: str
    title: str
    kind: EntryKind
    derived: bool
    references: tuple[CatalogueReference, ...]
    key: KeyPair | None
    form: str | None
    ordinal: str | None
    instruments: frozenset[str]
    conventional: frozenset[str]
    names: tuple[str, ...]
    scoring: frozenset[str] | None = None


@dataclass(frozen=True, slots=True)
class Target:
    id: str
    title: str
    work_class: str
    part_type: str | None
    other_hand: bool | None
    credited: bool
    inherited: frozenset[str]
    parents: tuple[str, ...]
    children: int
    references: tuple[CatalogueReference, ...]
    key: KeyPair | None
    has_composition: bool
    form: str | None
    ordinal: str | None
    instruments: frozenset[str]
    names: tuple[str, ...]
    alias_count: int
    originals: frozenset[str]
    derived_from: frozenset[str]
    item_number: str | None
    ordering_keys: Mapping[str, int | None]
    scoring: frozenset[str] | None = None

    @property
    def tailed(self) -> bool:
        return ":" in self.title


def entry_from_normalized(record: Mapping[str, Any]) -> Entry:
    references = tuple(CatalogueReference.from_json(r) for r in record["catalogue_references"])
    title = str(record["title"])
    if ":" in title:
        kind: EntryKind = "excerpt"
    elif any(r.sub_number for r in references):
        kind = "item"
    else:
        kind = "whole"
    instruments = frozenset(i["name"] for i in record["instruments"] if i["provenance"] != "ensemble_convention")
    conventional = frozenset(i["name"] for i in record["instruments"])
    return Entry(
        id=str(record["id"]),
        title=title,
        kind=kind,
        derived=bool(_DERIVED.search(f"{title} {record.get('subtitle') or ''}")),
        references=references,
        key=_key_pair(record.get("key")),
        form=record.get("form"),
        ordinal=ordinal(title, references),
        instruments=instruments,
        conventional=conventional,
        names=name_variants(title, references),
        scoring=scoring(title, references),
    )


def target_from_classified(record: Mapping[str, Any]) -> Target:
    disambiguation = str(record.get("disambiguation") or "")
    references = renumbered(
        tuple(CatalogueReference.from_json(r) for r in record["catalogue_references"]), disambiguation
    )
    title = str(record["title"])
    key = _key_pair(record.get("key"))
    if key is None:
        parsed = parse_key(_head(title)).key
        key = (parsed.tonic, parsed.mode) if parsed else None
    evidence = record["evidence"]
    tail = title.split(":", 1)[1] if ":" in title else ""
    item = _ITEM_NUMBER.search(tail)
    names: dict[str, None] = {}
    for text in (title, *(a["name"] for a in record["aliases"])):
        names.update(dict.fromkeys(name_variants(text, references)))
    return Target(
        id=str(record["id"]),
        title=title,
        work_class=str(record["class"]),
        part_type=record.get("part_type"),
        other_hand=record.get("other_hand"),
        credited=bool(record["credited_as_composer"]),
        inherited=frozenset(record["inherited_flags"]),
        parents=tuple(p["id"] for p in record["parents"]),
        children=len(record["children"]),
        references=references,
        key=key,
        has_composition=record.get("composition") is not None,
        form=classify_form(soft_fold(_head(title))),
        ordinal=ordinal(title, references),
        instruments=frozenset(instruments_in(fold(_head(title)))),
        names=tuple(names),
        alias_count=len(record["aliases"]),
        originals=frozenset(m.group(1) for item in evidence if (m := _ORIGINAL_EVIDENCE.match(item))),
        derived_from=frozenset(m.group(1) for item in evidence if (m := _DERIVED_EVIDENCE.match(item))),
        item_number=item.group(1).lower() if item else None,
        ordering_keys={p["id"]: p["ordering_key"] for p in record["parents"]},
        scoring=_target_scoring(title, disambiguation, references),
    )


@dataclass(frozen=True, slots=True)
class Catalogue:
    targets: Mapping[str, Target]
    by_reference: Mapping[tuple[str, str], frozenset[str]]
    by_token: Mapping[str, frozenset[str]]
    incoming: Mapping[str, int]

    @classmethod
    def build(cls, targets: Iterable[Target]) -> Catalogue:
        indexed = {t.id: t for t in targets}
        by_reference: dict[tuple[str, str], set[str]] = defaultdict(set)
        by_token: dict[str, set[str]] = defaultdict(set)
        incoming: Counter[str] = Counter()
        for target in indexed.values():
            for reference in target.references:
                for identifier in reference.identifiers():
                    by_reference[reference.system, identifier].add(target.id)
            for name in target.names:
                for token in _tokens(name):
                    by_token[token].add(target.id)
            incoming.update(target.derived_from | set(target.parents))
        return cls(
            indexed,
            {k: frozenset(v) for k, v in by_reference.items()},
            {k: frozenset(v) for k, v in by_token.items()},
            incoming,
        )

    def sharing(self, reference: CatalogueReference) -> list[Target]:
        ids: set[str] = set()
        for identifier in reference.identifiers():
            ids |= self.by_reference.get((reference.system, identifier), frozenset())
        return [self.targets[i] for i in sorted(ids)]

    def ancestors(self, target_id: str) -> set[str]:
        return self._closure(target_id, lambda t: t.parents)

    def originals(self, target_id: str) -> set[str]:
        return self._closure(target_id, lambda t: t.originals)

    def lineage(self, target_id: str) -> set[str]:
        return {target_id} | self._closure(target_id, lambda t: t.originals | t.derived_from)

    def related(self, first: str, second: str) -> bool:
        return bool(self.lineage(first) & self.lineage(second))

    def _closure(self, target_id: str, step: Callable[[Target], Iterable[str]]) -> set[str]:
        seen: set[str] = set()
        frontier = [target_id]
        while frontier:
            current = self.targets.get(frontier.pop())
            if current is None:
                continue
            for linked in step(current):
                if linked not in seen:
                    seen.add(linked)
                    frontier.append(linked)
        return seen

    def structure(self, target: Target) -> tuple[int, int, int]:
        return (
            target.children + self.incoming.get(target.id, 0),
            int(target.key is not None) + int(target.has_composition),
            target.alias_count,
        )


def _identifiers(references: Iterable[CatalogueReference], system: str) -> frozenset[str]:
    return frozenset(i for r in references if r.system == system for i in r.identifiers())


def _same_reference(mine: CatalogueReference, theirs: CatalogueReference) -> bool:
    return mine.system == theirs.system and bool(mine.identifiers() & theirs.identifiers())


def shares_reference(entry: Entry, target: Target) -> bool:
    return any(
        _same_reference(mine, theirs) and (mine.sub_number or None) == (theirs.sub_number or None)
        for mine in entry.references
        for theirs in target.references
    )


def reference_conflict(entry: Entry, target: Target) -> str | None:
    for system in {r.system for r in entry.references} & {r.system for r in target.references}:
        if not _identifiers(entry.references, system) & _identifiers(target.references, system):
            return f"reference_conflict:{system}"
    for mine in entry.references:
        for theirs in target.references:
            numbered = _same_reference(mine, theirs) and mine.sub_number and theirs.sub_number
            if numbered and mine.sub_number != theirs.sub_number:
                return f"sub_number_conflict:{mine.system}"
    return None


def similarity(entry: Entry, target: Target) -> float:
    best = 0.0
    for mine in entry.names:
        for theirs in target.names:
            matcher = SequenceMatcher(None, mine, theirs)
            if matcher.real_quick_ratio() > best and matcher.quick_ratio() > best:
                best = max(best, matcher.ratio())
    return best


def containment(entry: Entry, target: Target) -> float:
    best = 0.0
    for mine in entry.names:
        wanted = _tokens(mine)
        if not wanted:
            continue
        for theirs in target.names:
            best = max(best, len(wanted & _tokens(theirs)) / len(wanted))
    return best


def _rank(target: Target) -> int:
    if target.work_class == "version":
        return 1
    if target.work_class == "arrangement":
        return 2
    return 0


def _own_arrangement(target: Target) -> bool:
    return target.work_class == "arrangement" and target.other_hand is False


def veto(entry: Entry, target: Target, tier: int) -> str | None:
    if not target.credited and not (_own_arrangement(target) and tier <= 2):
        return "not_credited_as_composer"
    if target.work_class == "noise":
        return "noise"
    if "ancestor_noise" in target.inherited:
        return "ancestor_noise"
    if not entry.derived:
        if target.work_class == "arrangement" and target.other_hand is not False:
            return "arrangement"
        if target.work_class == "version" and target.other_hand:
            return "version_by_other_hand"
        flags = target.inherited & _EXCLUDING_FLAGS
        if flags:
            return min(flags)
    if target.work_class == "part" and target.part_type not in _PARTS_FOR_KIND[entry.kind]:
        return f"part_type:{target.part_type}"
    conflict = reference_conflict(entry, target)
    if conflict:
        return conflict
    if tier >= 3 and entry.ordinal and target.ordinal and entry.ordinal != target.ordinal:
        return "ordinal_conflict"
    if tier >= 3 and entry.form and target.form and entry.form != target.form:
        return "form_conflict"
    return None


def _families(instruments: frozenset[str]) -> frozenset[str]:
    return frozenset("Keyboard" if name in _KEYBOARDS else name for name in instruments)


def _signals(entry: Entry, target: Target) -> list[str]:
    signals = []
    if entry.key and target.key:
        signals.append("key_agrees" if entry.key[0] == target.key[0] else "key_conflict")
    if entry.ordinal and target.ordinal and entry.ordinal != target.ordinal:
        signals.append("ordinal_conflict")
    if entry.form and target.form and entry.form != target.form:
        signals.append("form_differs")
    if entry.instruments and target.instruments and not _families(entry.instruments) & _families(target.instruments):
        signals.append("instrument_conflict")
    return signals


@dataclass(slots=True)
class Resolution:
    remaining: list[Target]
    evidence: list[str] = field(default_factory=list)
    chosen: Target | None = None
    blocked: str | None = None
    mains: frozenset[str] = frozenset()


def _narrow(resolution: Resolution, keep: list[Target], label: str) -> None:
    dropped = len(resolution.remaining) - len(keep)
    if keep and dropped:
        resolution.evidence.append(f"{label}:{dropped}")
        resolution.remaining = keep


def _lineages(targets: list[Target], catalogue: Catalogue) -> list[list[Target]]:
    groups: list[list[Target]] = []
    for target in targets:
        joined = [g for g in groups if any(catalogue.related(target.id, other.id) for other in g)]
        merged = [target, *(t for g in joined for t in g)]
        groups = [g for g in groups if g not in joined] + [merged]
    return groups


def _main_entity(group: list[Target], catalogue: Catalogue) -> Target:
    ids = {t.id for t in group}
    versions = [t for t in group if t.work_class != "arrangement"] or group
    return max(
        versions,
        key=lambda t: (catalogue.structure(t), not catalogue.originals(t.id) & ids, _rank(t) == 0, t.id),
    )


def _choose_versions(resolution: Resolution, entry: Entry, catalogue: Catalogue) -> None:
    if entry.derived or len(resolution.remaining) < 2:
        return
    groups = [g for g in _lineages(resolution.remaining, catalogue) if len(g) > 1]
    if entry.scoring:
        exact = [t for t in resolution.remaining if t.scoring == entry.scoring]
        if len(exact) == 1:
            chosen = exact[0]
            resolution.mains = frozenset({chosen.id})
            family = {t.id for g in groups if chosen in g for t in g}
            stated = {t.id for t in resolution.remaining if t.scoring}
            keep = [t for t in resolution.remaining if t.id not in family | stated or t is chosen]
            _narrow(resolution, keep, "version_by_scoring")
            return
        if not exact and any(t.scoring for t in resolution.remaining):
            resolution.blocked = "version_unresolved"
            return
    if not groups:
        return
    members = {t.id for g in groups for t in g}
    mains = frozenset(_main_entity(g, catalogue).id for g in groups)
    resolution.mains = mains
    _narrow(resolution, [t for t in resolution.remaining if t.id not in members or t.id in mains], "main_entity")


def _filter(resolution: Resolution, entry: Entry, catalogue: Catalogue) -> None:
    if entry.kind == "whole":
        ids = {t.id for t in resolution.remaining}
        _narrow(resolution, [t for t in resolution.remaining if not catalogue.ancestors(t.id) & ids], "kept_enclosing")
    _choose_versions(resolution, entry, catalogue)
    if resolution.blocked:
        return
    ranks = {t.id: 0 if t.id in resolution.mains else _rank(t) for t in resolution.remaining}
    best = min(ranks.values())
    _narrow(resolution, [t for t in resolution.remaining if ranks[t.id] == best], "preferred_class")
    if entry.form and any(t.form == entry.form for t in resolution.remaining):
        _narrow(resolution, [t for t in resolution.remaining if t.form in {None, entry.form}], "form_filter")
    if entry.instruments and any(t.instruments == entry.instruments for t in resolution.remaining):
        compatible = [t for t in resolution.remaining if not t.instruments or t.instruments == entry.instruments]
        _narrow(resolution, compatible, "instrument_filter")


def _by_key(entry: Entry, remaining: list[Target]) -> Target | None:
    if entry.key is None:
        return None
    agreeing = [t for t in remaining if t.key == entry.key]
    conflicting = [t for t in remaining if t.key is not None and t.key[0] != entry.key[0]]
    if len(agreeing) == 1 and len(agreeing) + len(conflicting) == len(remaining):
        return agreeing[0]
    return None


def _by_similarity(entry: Entry, remaining: list[Target]) -> Target | None:
    scored = sorted(((similarity(entry, t), t.id, t) for t in remaining), reverse=True)
    best, runner_up = scored[0][0], scored[1][0]
    if best >= TIEBREAK_SIMILARITY and best - runner_up >= TIEBREAK_MARGIN:
        return scored[0][2]
    return None


def _by_structure(remaining: list[Target], catalogue: Catalogue) -> Target | None:
    for first, second in combinations(remaining, 2):
        pairs = (SequenceMatcher(None, a, b).ratio() for a in first.names for b in second.names)
        if max(pairs, default=0.0) < DUPLICATE_SIMILARITY:
            return None
    scored = sorted(((catalogue.structure(t), t.id, t) for t in remaining), reverse=True)
    return scored[0][2] if scored[0][0] > scored[1][0] else None


def resolve(candidates: list[Target], entry: Entry, catalogue: Catalogue, tier: int) -> Resolution:
    resolution = Resolution(sorted(candidates, key=lambda t: t.id))
    _filter(resolution, entry, catalogue)
    if resolution.blocked:
        return resolution
    if len(resolution.remaining) == 1:
        resolution.chosen = resolution.remaining[0]
        return resolution
    chosen = _by_key(entry, resolution.remaining)
    if chosen:
        resolution.evidence.append("tiebreak:key")
    if chosen is None and tier <= 2:
        titles = [fold(t.title) for t in resolution.remaining]
        extending = [
            t
            for t, title in zip(resolution.remaining, titles, strict=True)
            if any(title != other and title.startswith(other) for other in titles)
        ]
        _narrow(resolution, [t for t in resolution.remaining if t not in extending], "extended_titles_dropped")
        if len(resolution.remaining) == 1:
            chosen = resolution.remaining[0]
    if chosen is None and tier <= 2:
        untailed = [t for t in resolution.remaining if not t.tailed]
        if len(untailed) == 1 and len(resolution.remaining) > 1:
            chosen = untailed[0]
            resolution.evidence.append("tiebreak:untailed_title")
        elif untailed:
            _narrow(resolution, untailed, "tailed_titles_dropped")
            if len(resolution.remaining) == 1:
                chosen = resolution.remaining[0]
    if chosen is None and tier <= 4:
        chosen = _by_similarity(entry, resolution.remaining)
        if chosen:
            resolution.evidence.append("tiebreak:title_similarity")
    if chosen is None and tier <= 2:
        chosen = _by_structure(resolution.remaining, catalogue)
        if chosen:
            others = sorted(t.id for t in resolution.remaining if t is not chosen)
            resolution.evidence.append(f"tiebreak:musicbrainz_duplicates:{','.join(others)}")
    resolution.chosen = chosen
    return resolution


@dataclass(slots=True)
class Outcome:
    status: Status
    tier: int | None
    target: Target | None
    evidence: list[str]
    flags: list[str]
    candidates: list[Target]
    rejected: list[tuple[Target, str]]


def _blocking(tier: int) -> frozenset[str]:
    if tier <= 2:
        return frozenset({"ordinal_conflict", "instrument_conflict"})
    if tier <= 4:
        return frozenset({"ordinal_conflict", "key_conflict", "instrument_conflict"})
    return frozenset({"key_conflict", "instrument_conflict"})


def _decide(entry: Entry, tier: int, pool: list[Target], catalogue: Catalogue, evidence: list[str]) -> Outcome | None:
    eligible, rejected = [], []
    for target in pool:
        reason = veto(entry, target, tier)
        if reason:
            rejected.append((target, reason))
        else:
            eligible.append(target)
    if not eligible:
        return None
    resolution = resolve(eligible, entry, catalogue, tier)
    evidence = evidence + resolution.evidence
    chosen = resolution.chosen
    if chosen is None:
        flag = resolution.blocked or "several_candidates"
        return Outcome("ambiguous", tier, None, evidence, [flag], resolution.remaining, rejected)
    signals = _signals(entry, chosen)
    evidence.extend(s for s in signals if s == "key_agrees")
    flags = [s for s in signals if s != "key_agrees"]
    supported = "key_agrees" in signals or (bool(chosen.instruments) and chosen.instruments == entry.conventional)
    divergent = {"form_differs", "instrument_conflict"} & set(flags)
    if tier <= 2 and divergent and not supported and containment(entry, chosen) < TITLE_CONTAINMENT:
        flags.append("title_mismatch")
        return Outcome("unmatched", tier, None, evidence, flags, [chosen, *resolution.remaining[1:]], rejected)
    if tier == 5 and entry.references and not chosen.references:
        flags.append("reference_unconfirmed")
    if _own_arrangement(chosen):
        evidence.append("own_arrangement")
    others = [t for t in resolution.remaining if t is not chosen]
    if _blocking(tier) & set(flags):
        return Outcome("ambiguous", tier, None, evidence, flags, [chosen, *others], rejected)
    return Outcome("matched", tier, chosen, evidence, flags, others, rejected)


def _fallback(entry: Entry, tier: int, rejected: list[tuple[Target, str]], catalogue: Catalogue) -> Outcome | None:
    if entry.kind == "whole":
        own: list[Target] = []
        for target, reason in rejected:
            if not reason.startswith("part_type:"):
                continue
            parents = [catalogue.targets[p] for p in target.parents if p in catalogue.targets]
            if not any(shares_reference(entry, p) for p in parents):
                own.extend([target, *parents])
        if own:
            unique = list({t.id: t for t in own}.values())
            flag = "reference_in_part_only" if tier <= 2 else "part_only_candidates"
            return Outcome("ambiguous", tier, None, [], [flag], unique, rejected)
    others = [t for t, reason in rejected if reason in _OTHER_HAND_VETOES and not t.parents]
    if others:
        return Outcome("ambiguous", tier, None, [], ["only_other_hand_candidates"], others, rejected)
    return None


def _tier_one(entry: Entry, catalogue: Catalogue) -> tuple[list[Target], list[str]]:
    pool = {t.id: t for r in entry.references for t in catalogue.sharing(r) if shares_reference(entry, t)}
    return [pool[k] for k in sorted(pool)], ["reference_equal"]


def _tier_two(entry: Entry, catalogue: Catalogue) -> tuple[list[Target], list[str]]:
    pool: dict[str, Target] = {}
    for reference in entry.references:
        if not reference.sub_number:
            continue
        number = reference.sub_number.lower()
        wholes = {
            t.id
            for t in catalogue.sharing(reference)
            if any(_same_reference(reference, r) and not r.sub_number for r in t.references)
        }
        for target in catalogue.targets.values():
            parents = wholes.intersection(target.parents)
            if not parents:
                continue
            by_title = target.item_number == number
            by_order = target.part_type == "collection_item" and any(
                str(target.ordering_keys.get(p)) == number for p in parents
            )
            if by_title or by_order:
                pool[target.id] = target
    return [pool[k] for k in sorted(pool)], ["item_of_referenced_whole"]


def _tier_three(entry: Entry, catalogue: Catalogue) -> tuple[list[Target], list[str]]:
    if not entry.form or not entry.ordinal:
        return [], []
    pool = [
        t
        for t in catalogue.targets.values()
        if t.form == entry.form
        and t.ordinal == entry.ordinal
        and (not entry.instruments or not t.instruments or entry.instruments == t.instruments)
    ]
    return pool, [f"form:{entry.form}", f"ordinal:{entry.ordinal}"]


def _tier_four(entry: Entry, catalogue: Catalogue) -> tuple[list[Target], list[str]]:
    if not entry.form or not entry.key or not entry.key[1]:
        return [], []
    pool = [
        t
        for t in catalogue.targets.values()
        if t.form == entry.form and t.key == entry.key and t.instruments == entry.instruments
    ]
    return pool, [f"form:{entry.form}", f"key:{entry.key[0]} {entry.key[1]}"]


def _tier_five(entry: Entry, catalogue: Catalogue) -> Outcome | None:
    ids: set[str] = set()
    for name in entry.names:
        for token in _tokens(name):
            ids |= catalogue.by_token.get(token, frozenset())
    scored = []
    other_hand = []
    for target_id in sorted(ids):
        target = catalogue.targets[target_id]
        reason = veto(entry, target, 5)
        score = similarity(entry, target)
        compatible = reference_conflict(entry, target) is None and not set(_signals(entry, target)) - {"key_agrees"}
        if reason in _OTHER_HAND_VETOES and compatible and not target.parents and score >= SIMILARITY_THRESHOLD:
            other_hand.append((target, reason))
        if reason is None and score >= SIMILARITY_THRESHOLD - SIMILARITY_MARGIN:
            scored.append((score, target))
    if not scored or max(score for score, _ in scored) < SIMILARITY_THRESHOLD:
        if other_hand:
            candidates = [t for t, _ in other_hand]
            return Outcome("ambiguous", 5, None, [], ["only_other_hand_candidates"], candidates, other_hand)
        return None
    resolution = Resolution([t for _, t in scored])
    _filter(resolution, entry, catalogue)
    if resolution.blocked:
        candidates = sorted(resolution.remaining, key=lambda t: t.id)
        return Outcome("ambiguous", 5, None, resolution.evidence, [resolution.blocked], candidates, [])
    ranked = sorted(((similarity(entry, t), t.id, t) for t in resolution.remaining), reverse=True)
    evidence = [f"similarity:{ranked[0][0]:.3f}", *resolution.evidence]
    runner_up = ranked[1][0] if len(ranked) > 1 else 0.0
    candidates = [t for _, _, t in ranked]
    if ranked[0][0] < SIMILARITY_THRESHOLD or ranked[0][0] - runner_up < SIMILARITY_MARGIN:
        chosen = _by_key(entry, [t for s, _, t in ranked if ranked[0][0] - s < SIMILARITY_MARGIN])
        if chosen is None:
            return Outcome("ambiguous", 5, None, evidence, ["insufficient_margin"], candidates, [])
        evidence.append("tiebreak:key")
        ranked = [r for r in ranked if r[2] is chosen] + [r for r in ranked if r[2] is not chosen]
    chosen = ranked[0][2]
    outcome = _decide(entry, 5, [chosen], catalogue, evidence)
    if outcome is not None:
        outcome.candidates = [t for t in candidates if t is not outcome.target]
    return outcome


_BUILDERS: tuple[tuple[int, Callable[[Entry, Catalogue], tuple[list[Target], list[str]]]], ...] = (
    (1, _tier_one),
    (2, _tier_two),
    (3, _tier_three),
    (4, _tier_four),
)


def grouped_references(entry: Entry, chosen: Target, catalogue: Catalogue) -> list[CatalogueReference]:
    systems = {r.system for r in entry.references if any(_same_reference(r, theirs) for theirs in chosen.references)}
    return [
        r
        for r in entry.references
        if r.system in systems
        and not any(_same_reference(r, theirs) and r.sub_number == theirs.sub_number for theirs in chosen.references)
        and catalogue.sharing(r)
        and not any(catalogue.related(chosen.id, t.id) for t in catalogue.sharing(r))
    ]


def _known_reference(entry: Entry, catalogue: Catalogue) -> bool:
    for reference in entry.references:
        for target in catalogue.sharing(reference):
            reason = veto(entry, target, 1)
            if shares_reference(entry, target) and (reason is None or reason.startswith("part_type:")):
                return True
    return False


def match_entry(entry: Entry, catalogue: Catalogue) -> Outcome:
    rejected: list[tuple[Target, str]] = []
    fallback: Outcome | None = None
    known = _known_reference(entry, catalogue)
    for tier, build in _BUILDERS:
        if known and tier > 2:
            break
        pool, evidence = build(entry, catalogue)
        if not pool:
            continue
        outcome = _decide(entry, tier, pool, catalogue, evidence)
        if outcome is not None and outcome.target is not None and grouped_references(entry, outcome.target, catalogue):
            candidates = [outcome.target, *outcome.candidates]
            return Outcome("unmatched", tier, None, outcome.evidence, ["grouped_entry"], candidates, rejected)
        if outcome is not None:
            outcome.rejected = rejected + outcome.rejected
            return outcome
        vetoed = [(t, veto(entry, t, tier) or "") for t in pool]
        rejected.extend(vetoed)
        if fallback is None:
            fallback = _fallback(entry, tier, vetoed, catalogue)
    outcome = None if known else _tier_five(entry, catalogue)
    if outcome is not None:
        outcome.rejected = rejected + outcome.rejected
        return outcome
    if fallback is not None:
        fallback.rejected = rejected
        return fallback
    return Outcome("unmatched", None, None, [], ["reference_elsewhere"] if known else [], [], rejected)


def _candidate_json(target: Target, entry: Entry) -> dict[str, Any]:
    return {
        "id": target.id,
        "title": target.title,
        "class": target.work_class,
        "part_type": target.part_type,
        "similarity": round(similarity(entry, target), 3),
    }


def _target_json(target: Target) -> dict[str, Any]:
    return {
        "id": target.id,
        "title": target.title,
        "class": target.work_class,
        "part_type": target.part_type,
        "other_hand": target.other_hand,
    }


def _outcome_json(entry: Entry, outcome: Outcome) -> dict[str, Any]:
    seen: set[str] = set()
    rejected = []
    for target, reason in outcome.rejected:
        if target.id not in seen:
            seen.add(target.id)
            rejected.append({**_candidate_json(target, entry), "veto": reason})
    return {
        "openopus_id": entry.id,
        "title": entry.title,
        "kind": entry.kind,
        "status": outcome.status,
        "tier": outcome.tier,
        "tier_name": TIERS.get(outcome.tier) if outcome.tier else None,
        "musicbrainz_id": outcome.target.id if outcome.target else None,
        "target": _target_json(outcome.target) if outcome.target else None,
        "evidence": outcome.evidence,
        "flags": outcome.flags,
        "candidates": [_candidate_json(t, entry) for t in outcome.candidates],
        "rejected": sorted(rejected, key=lambda r: (r["veto"], r["id"])),
        "matcher_version": MATCHER_VERSION,
    }


def match_catalogue(
    normalized: Iterable[Mapping[str, Any]], classified: Iterable[Mapping[str, Any]]
) -> list[dict[str, Any]]:
    catalogue = Catalogue.build(target_from_classified(r) for r in classified)
    entries = sorted((entry_from_normalized(r) for r in normalized), key=lambda e: int(e.id))
    records = [_outcome_json(entry, match_entry(entry, catalogue)) for entry in entries]
    landings: dict[str, list[str]] = defaultdict(list)
    for record in records:
        if record["musicbrainz_id"]:
            landings[record["musicbrainz_id"]].append(record["openopus_id"])
    for record in records:
        others = [i for i in landings.get(record["musicbrainz_id"] or "", []) if i != record["openopus_id"]]
        if others:
            record["flags"].append("duplicate_landing")
            record["shared_with"] = others
        record["review"] = record["status"] == "ambiguous" or bool(REVIEW_FLAGS & set(record["flags"]))
    return records


def summarize(records: list[dict[str, Any]]) -> dict[str, Any]:
    return {
        "entries": len(records),
        "status": dict(sorted(Counter(r["status"] for r in records).items())),
        "matched_by_tier": dict(sorted(Counter(r["tier_name"] for r in records if r["status"] == "matched").items())),
        "target_class": dict(sorted(Counter(r["target"]["class"] for r in records if r["target"]).items())),
        "flags": dict(sorted(Counter(f for r in records for f in r["flags"]).items())),
        "review": sum(1 for r in records if r["review"]),
    }
