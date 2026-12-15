import gzip
import hashlib
import json
import os
import tempfile
from pathlib import Path
from typing import Any

type JSON = Any


def dumps(value: JSON) -> str:
    return json.dumps(value, ensure_ascii=False, indent=2) + "\n"


def read_json(path: Path) -> JSON:
    if path.suffix == ".gz":
        with gzip.open(path, "rt", encoding="utf-8") as handle:
            return json.load(handle)
    return json.loads(path.read_text(encoding="utf-8"))


def write_bytes_atomic(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.", suffix=".tmp")
    try:
        with os.fdopen(descriptor, "wb") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        Path(temporary).replace(path)
    except BaseException:
        Path(temporary).unlink(missing_ok=True)
        raise


def write_json(path: Path, value: JSON) -> None:
    text = dumps(value).encode("utf-8")
    if path.suffix == ".gz":
        text = gzip.compress(text, mtime=0)
    write_bytes_atomic(path, text)


def digest_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def digest_json(value: JSON) -> str:
    return digest_bytes(json.dumps(value, ensure_ascii=False, sort_keys=True).encode("utf-8"))


def digest_file(path: Path) -> str:
    return digest_bytes(path.read_bytes())


def write_compact_json(path: Path, value: JSON) -> None:
    text = json.dumps(value, ensure_ascii=False, separators=(",", ":")) + "\n"
    write_bytes_atomic(path, text.encode("utf-8"))
