import re
from dataclasses import dataclass
from typing import Literal

type InstrumentProvenance = Literal["openopus_text_rule_v2", "ensemble_convention"]

INSTRUMENTS: dict[str, str] = {
    "Piano": r"pianos?|pianofortes?|fortepianos?",
    "Violin": r"violins?|violons?|violinen?",
    "Cello": r"cellos?|violoncellos?|violoncelles?",
    "Viola": r"violas?(?!\s+(?:da|de|d)\s+(?:gamba|amore|braccio))",
    "Viola da gamba": r"viola\s+(?:da|de)\s+gamba|viols?",
    "Viola d'amore": r"viola\s+d\s?amore|viole\s+d\s?amour",
    "Double bass": r"double\s+bass(?:es)?|contrabass(?:es)?|contrebasses?",
    "Flute": r"flutes?",
    "Piccolo": r"piccolos?",
    "Recorder": r"recorders?|flute\s+a\s+bec",
    "Oboe": r"oboes?|hautbois",
    "Oboe d'amore": r"oboes?\s+d\s?amore",
    "Oboe da caccia": r"oboes?\s+da\s+caccia",
    "English horn": r"english\s+horns?|cor\s+anglais",
    "Clarinet": r"clarinets?|clarinettes?",
    "Bass clarinet": r"bass\s+clarinets?",
    "Basset horn": r"basset+\s+horns?|bassetthorn",
    "Chalumeau": r"chalumeaux?",
    "Bassoon": r"bassoons?|bassons?",
    "Contrabassoon": r"contrabassoons?",
    "Horn": r"(?:french\s+)?horns?",
    "Trumpet": r"trumpets?|trompettes?",
    "Cornet": r"cornets?",
    "Trombone": r"trombones?",
    "Tuba": r"tubas?",
    "Harp": r"harps?|harpes?",
    "Harpsichord": r"harpsichords?|clavecins?|cembalo",
    "Clavichord": r"clavichords?",
    "Organ": r"organs?|orgues?|orgel",
    "Guitar": r"guitars?|guitares?|gitarre",
    "Lute": r"lutes?|luths?|laute",
    "Theorbo": r"theorbos?|tiorba",
    "Mandolin": r"mandolins?|mandolines?",
    "Saxophone": r"saxophones?|saxaphones?",
    "Accordion": r"accordions?",
    "Bandoneon": r"bandoneons?",
    "Harmonica": r"harmonicas?",
    "Glass harmonica": r"glass\s+harmonicas?",
    "Baryton": r"barytons?",
    "Marimba": r"marimbas?",
    "Vibraphone": r"vibraphones?",
    "Xylophone": r"xylophones?",
    "Timpani": r"timpani|kettledrums?",
    "Percussion": r"percussion",
    "Celesta": r"celestas?",
    "Ondes Martenot": r"ondes\s+martenot",
    "Keyboard": r"keyboards?",
}

_ORDERED = sorted(INSTRUMENTS.items(), key=lambda item: -len(item[0]))
_NAMES = [name for name, _ in _ORDERED]
_PATTERN = re.compile("|".join(f"(?P<i{index}>\\b(?:{pattern})\\b)" for index, (_, pattern) in enumerate(_ORDERED)))
_IGNORED = re.compile(r"\balto\b|\bsoprano\s+(?:saxophone|recorder)s?\b")

SEARCH_ALIASES: dict[str, str] = {
    "Cello": "violoncelle",
    "Violin": "violon",
    "Viola": "alto",
    "Flute": "flute traversiere",
    "Oboe": "hautbois",
    "Clarinet": "clarinette",
    "Bassoon": "basson",
    "Horn": "cor",
    "Trumpet": "trompette",
    "Harp": "harpe",
    "Organ": "orgue",
    "Harpsichord": "clavecin",
    "Guitar": "guitare",
    "Double bass": "contrebasse",
}

CONCERTANT_FORMS = frozenset({"Concerto", "Concertino", "Concerto grosso", "Sinfonia concertante"})

ENSEMBLES: tuple[tuple[str, re.Pattern[str], tuple[str, ...], frozenset[str]], ...] = (
    (
        "string quartet",
        re.compile(
            r"\bstring\s+quartets?\b|\bquartets?\s+for\s+strings\b|\bquatuors?\s+a\s+cordes\b|\bstreichquartett"
        ),
        ("Violin", "Viola", "Cello"),
        frozenset(),
    ),
    (
        "string trio",
        re.compile(r"\bstring\s+trios?\b|\btrios?\s+for\s+strings\b|\bstreichtrio"),
        ("Violin", "Viola", "Cello"),
        frozenset({"Medieval", "Renaissance", "Baroque", "Classical"}),
    ),
    ("piano trio", re.compile(r"\bpiano\s+trios?\b|\bklaviertrio"), ("Piano", "Violin", "Cello"), frozenset()),
    (
        "piano quartet",
        re.compile(r"\bpiano\s+quartets?\b|\bklavierquartett"),
        ("Piano", "Violin", "Viola", "Cello"),
        frozenset(),
    ),
    (
        "piano quintet",
        re.compile(r"\bpiano\s+quintets?\b|\bklavierquintett"),
        ("Piano", "Violin", "Viola", "Cello"),
        frozenset(),
    ),
)
_EXPLICIT_SCORING = re.compile(r"\bfor\s+(?!strings\b)\w")


@dataclass(frozen=True, slots=True)
class Instrument:
    name: str
    provenance: InstrumentProvenance

    def to_json(self) -> dict[str, str]:
        return {"name": self.name, "provenance": self.provenance}


def instruments_in(folded: str) -> list[str]:
    text = _IGNORED.sub(" ", folded)
    names = (_NAMES[int(match.lastgroup[1:])] for match in _PATTERN.finditer(text) if match.lastgroup)
    return list(dict.fromkeys(names))


_CONCERTANT = re.compile(
    r"\b(?:sinfonia\s+concertante|symphoni[ey]\s+concertante|concert[oi]\s+gross[oi]|concertin[oi]|concertos?|concerti|konzert)\b"
)


def concertant_form(*folded_texts: str) -> str | None:
    for text in folded_texts:
        match = _CONCERTANT.search(text)
        if match:
            word = match.group(0)
            if "concertante" in word:
                return "Sinfonia concertante"
            if "gross" in word:
                return "Concerto grosso"
            return "Concertino" if word.startswith("concertin") else "Concerto"
    return None


def solo_instruments(title: str, description: str, form: str | None) -> list[str]:
    if form not in CONCERTANT_FORMS:
        return []
    for text in (title, description):
        explicit = re.findall(r"\bsolo\s+(?:\d+\s+)?([a-z]+(?:\s+[a-z]+)?)", text)
        if explicit and (found := instruments_in(" ".join(explicit))):
            return found
    match = re.search(r"\bconcert(?:os?|i|in[oi])\b", title)
    if match and form in {"Concerto", "Concertino"}:
        before = title[: match.start()].strip()
        hits = list(_PATTERN.finditer(_IGNORED.sub(" ", before)))
        if hits and hits[-1].end() == len(before):
            return instruments_in(before)
    if re.search(r"\b(?:a cinque|a [45678]|continuo)\b", f"{title} {description}"):
        return []
    for text in (title, description):
        match = re.search(
            r"\bfor\s+(.+?)\s+(?:and|with)\s+(?:(?:string|chamber|small|full|symphony)\s+)?"
            r"(?:orchestra|strings|wind instruments|wind ensemble)\b",
            text,
        )
        if match:
            return instruments_in(match.group(1))
        if form in {"Concerto", "Concertino"}:
            match = re.search(r"\bconcert(?:os?|i|in[oi])\s+for\s+(.+?)(?:\s+in\s+[a-g]\b|\s+op\b|\s+no\b|$)", text)
            if match and not re.search(r"\b(?:strings|orchestra|continuo|ensemble|winds|brass|band)\b", match.group(1)):
                return instruments_in(match.group(1))
    return []


def ensemble_convention(folded: str, epoch: str) -> tuple[str | None, list[str]]:
    if _EXPLICIT_SCORING.search(folded):
        return None, []
    for name, pattern, members, excluded_epochs in ENSEMBLES:
        if pattern.search(folded) and epoch not in excluded_epochs:
            return name, list(members)
    return None, []


def combine(text_derived: list[str], conventional: list[str]) -> list[Instrument]:
    result = [Instrument(name, "openopus_text_rule_v2") for name in text_derived]
    present = set(text_derived)
    result.extend(Instrument(name, "ensemble_convention") for name in conventional if name not in present)
    return result
