import hashlib
from pathlib import Path

CONTENT_FILES = ("composers.json", "redirects.json", "search.json")


def content_files(directory: Path) -> list[Path]:
    works = sorted((directory / "works").glob("*.json"), key=lambda p: (len(p.stem), p.stem))
    return [directory / name for name in CONTENT_FILES] + works


def content_digest(directory: Path) -> str:
    summary = hashlib.sha256()
    for path in content_files(directory):
        relative = path.relative_to(directory).as_posix()
        summary.update(f"{relative}\t{hashlib.sha256(path.read_bytes()).hexdigest()}\n".encode())
    return summary.hexdigest()
