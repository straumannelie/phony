import re
from dataclasses import dataclass
from typing import Literal

type Mode = Literal["major", "minor"]

_ACCIDENTAL_WORDS = r"(?:[- ]?(?:flat|sharp))"
_ENGLISH = re.compile(
    r"\bin\s+(?P<letter>[A-Ga-g])"
    rf"(?P<accidental>\s?{_ACCIDENTAL_WORDS}|♭|♯|b(?![a-z])|#)?"
    r"(?:\s+(?P<mode>(?i:major|minor)))?"
    r"(?![\w'’]|\.\s*[A-Z]\.|-(?i:dur|moll)\b)"
)
_SOLFEGE_NAMES = {"do": "C", "ut": "C", "re": "D", "ré": "D", "mi": "E", "fa": "F", "sol": "G", "la": "A", "si": "B"}
_SOLFEGE = re.compile(
    r"\b(?:in|en)\s+(?P<syllable>do|ut|re|ré|mi|fa|sol|la|si)"
    r"(?:\s+(?P<accidental>bemolle|diesis|bémol|dièse|bemol|diese))?"
    r"\s+(?P<mode>maggiore|minore|majeur|mineur)\b",
    re.IGNORECASE,
)
_GERMAN_NAMES = {
    "c": "C",
    "cis": "C-sharp",
    "des": "D-flat",
    "d": "D",
    "dis": "D-sharp",
    "es": "E-flat",
    "e": "E",
    "f": "F",
    "fis": "F-sharp",
    "ges": "G-flat",
    "g": "G",
    "gis": "G-sharp",
    "as": "A-flat",
    "a": "A",
    "ais": "A-sharp",
    "b": "B-flat",
    "h": "B",
}
_GERMAN = re.compile(r"(?<![\w-])(?P<name>[A-Ha-h](?:is|es|s)?)-(?P<mode>Dur|Moll|dur|moll)\b")
_ALTERNATIVE = re.compile(r"^\s+or\s+(?:[A-G](?![\w'’])|[A-G][- ]?(?:flat|sharp|b)\b|(?i:do|re|mi|fa|sol|la|si)\b)")


@dataclass(frozen=True, slots=True)
class Key:
    tonic: str
    mode: Mode | None
    raw: str

    def to_json(self) -> dict[str, str | None]:
        return {"tonic": self.tonic, "mode": self.mode, "raw": self.raw}


@dataclass(frozen=True, slots=True)
class KeyResult:
    key: Key | None
    mentions: int
    rejected: str | None


def _accidental(value: str | None) -> str:
    if not value:
        return ""
    lowered = value.strip(" -").lower()
    if lowered in {"flat", "b", "♭", "bemolle", "bémol", "bemol"}:
        return "-flat"
    if lowered in {"sharp", "#", "♯", "diesis", "dièse", "diese"}:
        return "-sharp"
    raise ValueError(f"Unknown accidental {value!r}")


def _mode(value: str | None) -> Mode | None:
    if value is None:
        return None
    lowered = value.lower()
    if lowered in {"major", "maggiore", "majeur", "dur"}:
        return "major"
    if lowered in {"minor", "minore", "mineur", "moll"}:
        return "minor"
    raise ValueError(f"Unknown mode {value!r}")


def _mentions(text: str) -> list[tuple[int, int, Key]]:
    found: list[tuple[int, int, Key]] = []
    for match in _ENGLISH.finditer(text):
        letter = match.group("letter")
        mode = _mode(match.group("mode"))
        if letter.islower() and mode is None:
            continue
        tonic = letter.upper() + _accidental(match.group("accidental"))
        found.append((match.start(), match.end(), Key(tonic, mode, match.group(0))))
    for match in _SOLFEGE.finditer(text):
        tonic = _SOLFEGE_NAMES[match.group("syllable").lower()] + _accidental(match.group("accidental"))
        found.append((match.start(), match.end(), Key(tonic, _mode(match.group("mode")), match.group(0))))
    for match in _GERMAN.finditer(text):
        name = match.group("name")
        tonic = _GERMAN_NAMES.get(name.lower())
        mode = _mode(match.group("mode"))
        if tonic is None:
            continue
        found.append((match.start(), match.end(), Key(tonic, mode, match.group(0))))
    return sorted(found, key=lambda item: item[0])


def parse_key(text: str) -> KeyResult:
    mentions = _mentions(text)
    if not mentions:
        return KeyResult(None, 0, None)
    distinct = {(k.tonic, k.mode) for _, _, k in mentions}
    if len(distinct) > 1:
        return KeyResult(None, len(mentions), "several_keys")
    _, end, key = mentions[0]
    if _ALTERNATIVE.match(text[end:]):
        return KeyResult(None, len(mentions), "alternative_keys")
    return KeyResult(key, len(mentions), None)
