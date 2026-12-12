import re
import unicodedata

_NON_WORD = re.compile(r"[^\w]+")


def clean(value: str | None) -> str:
    return " ".join((value or "").split())


def fold(value: str | None) -> str:
    decomposed = unicodedata.normalize("NFKD", (value or "").casefold())
    stripped = "".join(c for c in decomposed if not unicodedata.combining(c))
    return _NON_WORD.sub(" ", stripped).strip()


def fold_tokens(value: str | None) -> list[str]:
    return fold(value).split()


def soft_fold(value: str | None) -> str:
    decomposed = unicodedata.normalize("NFKD", (value or "").casefold())
    stripped = "".join(c for c in decomposed if not unicodedata.combining(c))
    return " ".join(stripped.replace("’", "'").split())
