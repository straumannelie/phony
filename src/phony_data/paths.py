import os
from dataclasses import dataclass
from pathlib import Path


def find_root(start: Path | None = None) -> Path:
    configured = os.environ.get("PHONY_ROOT")
    if configured:
        return Path(configured).resolve()
    current = (start or Path.cwd()).resolve()
    for candidate in (current, *current.parents):
        if (candidate / "config" / "catalogue_systems.toml").is_file():
            return candidate
    raise FileNotFoundError("Phony repository root not found; run inside the repository or set PHONY_ROOT")


@dataclass(frozen=True, slots=True)
class Paths:
    root: Path

    @classmethod
    def discover(cls, start: Path | None = None) -> Paths:
        return cls(find_root(start))

    @property
    def data(self) -> Path:
        return self.root / "data"

    @property
    def config(self) -> Path:
        return self.root / "config"

    @property
    def decisions(self) -> Path:
        return self.root / "decisions"

    @property
    def build(self) -> Path:
        return self.data / "build"

    @property
    def processed_composers(self) -> Path:
        return self.data / "processed" / "composers.json"

    @property
    def processed_works(self) -> Path:
        return self.data / "processed" / "works.json"

    @property
    def normalized_v1_works(self) -> Path:
        return self.data / "normalized" / "works.json"

    @property
    def enriched_composers(self) -> Path:
        return self.data / "enriched" / "composers.json"

    @property
    def legacy_musicbrainz_pages(self) -> Path:
        return self.data / "raw" / "musicbrainz" / "pages"

    @property
    def musicbrainz_cache(self) -> Path:
        return self.data / "raw" / "musicbrainz" / "works"

    @property
    def wikimedia_cache(self) -> Path:
        return self.data / "raw" / "wikimedia_cache"

    @property
    def catalogue_registry(self) -> Path:
        return self.config / "catalogue_systems.toml"

    @property
    def search_checks(self) -> Path:
        return self.config / "search_checks.toml"

    @property
    def ios(self) -> Path:
        return self.root / "ios"

    @property
    def musicbrainz_series(self) -> Path:
        return self.config / "musicbrainz_series.toml"

    @property
    def priority_composers(self) -> Path:
        return self.config / "priority_composers.toml"

    def stage(self, name: str) -> Path:
        return self.build / name
