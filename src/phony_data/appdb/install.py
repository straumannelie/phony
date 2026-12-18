import hashlib
import shutil
from dataclasses import dataclass
from pathlib import Path

CATALOGUE_NAME = "phony_catalogue.sqlite"
RESOURCES = Path("Phony") / "Phony" / "Resources"
CHECKSUM_NAME = "catalogue.sha256"
FIX = "uv run phony-data sqlite --install"


@dataclass(frozen=True, slots=True)
class Installed:
    database: Path
    checksum: Path
    digest: str


def file_digest(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def installed_database(ios: Path) -> Path:
    return ios / RESOURCES / CATALOGUE_NAME


def checksum_path(ios: Path) -> Path:
    return ios / CHECKSUM_NAME


def checksum_line(digest: str) -> str:
    return f"{digest}  {(RESOURCES / CATALOGUE_NAME).as_posix()}\n"


def expected_digest(ios: Path) -> str | None:
    path = checksum_path(ios)
    if not path.exists():
        return None
    fields = path.read_text(encoding="utf-8").split()
    return fields[0] if fields else ""


def install_catalogue(database: Path, ios: Path) -> Installed:
    target = installed_database(ios)
    target.parent.mkdir(parents=True, exist_ok=True)
    draft = target.with_suffix(".tmp")
    shutil.copyfile(database, draft)
    draft.replace(target)
    digest = file_digest(target)
    if digest != file_digest(database):
        raise OSError(f"The copy of {database} differs from its source")
    checksum = checksum_path(ios)
    checksum.write_text(checksum_line(digest), encoding="utf-8")
    return Installed(target, checksum, digest)
