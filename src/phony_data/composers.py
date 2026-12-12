import re
from dataclasses import dataclass
from typing import Any

from phony_data.jsonio import read_json
from phony_data.paths import Paths

_MBID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")


@dataclass(frozen=True, slots=True)
class ComposerIdentity:
    composer_id: str
    name: str
    epoch: str
    artist_ids: tuple[str, ...]

    @property
    def artist_id(self) -> str:
        if len(self.artist_ids) != 1:
            raise ValueError(f"Composer {self.composer_id} has {len(self.artist_ids)} MusicBrainz artist IDs")
        return self.artist_ids[0]


def load_identities(paths: Paths) -> dict[str, ComposerIdentity]:
    records: list[dict[str, Any]] = read_json(paths.enriched_composers)
    identities = {}
    for record in records:
        artist_ids = tuple(record.get("musicbrainz_artist_ids") or ())
        if any(not _MBID.match(a) for a in artist_ids):
            raise ValueError(f"Invalid MusicBrainz artist ID for composer {record['id']}")
        identities[record["id"]] = ComposerIdentity(record["id"], record["complete_name"], record["epoch"], artist_ids)
    return identities
