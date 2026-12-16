import hashlib
import json
import re
import time
import urllib.parse
from collections.abc import Callable, Iterable, Mapping, Sequence
from pathlib import Path
from typing import Any

from phony_data.musicbrainz.client import Transport, urllib_transport, user_agent

API = "https://www.wikidata.org/w/api.php"
LATIN_LANGUAGES = ("en", "fr", "de", "it")
CYRILLIC_LANGUAGE = "ru"
BATCH = 50
INTERVAL = 1.0
OK = 200
CYRILLIC = {
    "а": "a",
    "б": "b",
    "в": "v",
    "г": "g",
    "д": "d",
    "е": "e",
    "ё": "yo",
    "ж": "zh",
    "з": "z",
    "и": "i",
    "й": "y",
    "к": "k",
    "л": "l",
    "м": "m",
    "н": "n",
    "о": "o",
    "п": "p",
    "р": "r",
    "с": "s",
    "т": "t",
    "у": "u",
    "ф": "f",
    "х": "kh",
    "ц": "ts",
    "ч": "ch",
    "ш": "sh",
    "щ": "shch",
    "ъ": "",
    "ы": "y",
    "ь": "",
    "э": "e",
    "ю": "yu",
    "я": "ya",
    "і": "i",
}
VOWELS = frozenset("аеёиоуыэюя")
SIGNS = frozenset("ьъ")
IOTATED_AFTER_SIGN = {"е": "ye", "и": "yi"}
WORD_END_IOTA = ("ий", "ый", "ій")
CYRILLIC_RUN = re.compile(r"[а-яёі]+", re.IGNORECASE)


class NamesMissingError(RuntimeError):
    pass


def name_batches(wikidata_ids: Iterable[str]) -> list[list[str]]:
    ids = sorted(set(wikidata_ids), key=lambda q: int(q.removeprefix("Q")))
    return [ids[i : i + BATCH] for i in range(0, len(ids), BATCH)]


def names_url(ids: Sequence[str]) -> str:
    params = {
        "action": "wbgetentities",
        "ids": "|".join(ids),
        "props": "labels|aliases",
        "languages": "|".join((*LATIN_LANGUAGES, CYRILLIC_LANGUAGE)),
        "format": "json",
        "maxlag": "5",
    }
    return f"{API}?{urllib.parse.urlencode(sorted(params.items()))}"


def cache_path(cache_dir: Path, url: str) -> Path:
    return cache_dir / f"{hashlib.sha256(url.encode()).hexdigest()}.json"


def fetch_names(
    cache_dir: Path,
    wikidata_ids: Iterable[str],
    contact: str,
    transport: Transport = urllib_transport,
    sleep: Callable[[float], None] = time.sleep,
) -> int:
    fetched = 0
    for batch in name_batches(wikidata_ids):
        url = names_url(batch)
        path = cache_path(cache_dir, url)
        if path.exists():
            continue
        if fetched:
            sleep(INTERVAL)
        reply = transport(url, {"User-Agent": user_agent(contact), "Accept": "application/json"})
        body = json.loads(reply.body) if reply.status == OK else None
        if not isinstance(body, dict) or "entities" not in body:
            raise RuntimeError(f"Wikidata answered {reply.status} for {len(batch)} entities")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(body, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        fetched += 1
    return fetched


def load_name_entities(cache_dir: Path, wikidata_ids: Iterable[str]) -> dict[str, Any]:
    entities: dict[str, Any] = {}
    for batch in name_batches(wikidata_ids):
        path = cache_path(cache_dir, names_url(batch))
        if not path.exists():
            raise NamesMissingError("Composer names are not cached: run `phony-data fetch-names`")
        entities.update(json.loads(path.read_text(encoding="utf-8"))["entities"])
    return entities


def _transliterate_word(word: str) -> str:
    lower = word.lower()
    if lower.endswith(WORD_END_IOTA):
        return _transliterate_word(word[:-2]) + "y"
    out = []
    for i, letter in enumerate(lower):
        before = lower[i - 1] if i else ""
        if letter == "е" and (not before or before in VOWELS):
            out.append("ye")
        elif before in SIGNS and letter in IOTATED_AFTER_SIGN:
            out.append(IOTATED_AFTER_SIGN[letter])
        else:
            out.append(CYRILLIC.get(letter, letter))
    return "".join(out)


def transliterate(text: str) -> str:
    return CYRILLIC_RUN.sub(lambda run: _transliterate_word(run.group()), text)


def name_variants(entity: Mapping[str, Any]) -> list[str]:
    labels, aliases = entity.get("labels") or {}, entity.get("aliases") or {}

    def names(language: str) -> list[str]:
        label = labels.get(language)
        return ([label["value"]] if label else []) + [a["value"] for a in aliases.get(language, [])]

    variants = [n for language in LATIN_LANGUAGES for n in names(language)]
    variants += [transliterate(n) for n in names(CYRILLIC_LANGUAGE)]
    return list(dict.fromkeys(variants))
