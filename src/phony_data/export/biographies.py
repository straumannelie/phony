import re

ORPHANED_PUNCTUATION = re.compile(r"\((?:\s*[;,:])+\s*")


def without_orphaned_punctuation(text: str) -> str:
    return ORPHANED_PUNCTUATION.sub("(", text)
