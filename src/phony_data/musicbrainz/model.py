from dataclasses import dataclass
from typing import Any, Literal

type Direction = Literal["forward", "backward"]


@dataclass(frozen=True, slots=True)
class ArtistLink:
    type: str
    artist_id: str
    artist_name: str
    begin: str | None
    end: str | None


@dataclass(frozen=True, slots=True)
class WorkLink:
    type: str
    direction: Direction
    work_id: str
    title: str
    disambiguation: str
    attributes: tuple[str, ...]
    ordering_key: int | None


@dataclass(frozen=True, slots=True)
class Alias:
    name: str
    locale: str | None
    primary: bool
    type: str | None

    def to_json(self) -> dict[str, object]:
        return {"name": self.name, "locale": self.locale, "primary": self.primary, "type": self.type}


@dataclass(frozen=True, slots=True)
class MusicBrainzWork:
    id: str
    title: str
    disambiguation: str
    type: str | None
    key: str | None
    languages: tuple[str, ...]
    aliases: tuple[Alias, ...]
    artists: tuple[ArtistLink, ...]
    works: tuple[WorkLink, ...]

    def links(self, link_type: str, direction: Direction) -> list[WorkLink]:
        return [w for w in self.works if w.type == link_type and w.direction == direction]

    def artist_roles(self, artist_id: str) -> set[str]:
        return {a.type for a in self.artists if a.artist_id == artist_id}

    def others(self, role: str, artist_id: str) -> list[ArtistLink]:
        return [a for a in self.artists if a.type == role and a.artist_id != artist_id]


def _ordering_key(value: Any) -> int | None:
    return value if isinstance(value, int) and not isinstance(value, bool) else None


def parse_work(raw: dict[str, Any]) -> MusicBrainzWork:
    artists: list[ArtistLink] = []
    works: list[WorkLink] = []
    for relation in raw.get("relations") or []:
        target = relation.get("target-type")
        if target == "artist" and relation.get("artist"):
            artist = relation["artist"]
            artists.append(
                ArtistLink(
                    relation["type"], artist["id"], artist.get("name") or "", relation.get("begin"), relation.get("end")
                )
            )
        elif target == "work" and relation.get("work"):
            work = relation["work"]
            works.append(
                WorkLink(
                    type=relation["type"],
                    direction=relation["direction"],
                    work_id=work["id"],
                    title=work.get("title") or "",
                    disambiguation=work.get("disambiguation") or "",
                    attributes=tuple(relation.get("attributes") or ()),
                    ordering_key=_ordering_key(relation.get("ordering-key")),
                )
            )
    key = next((a.get("value") for a in raw.get("attributes") or [] if a.get("type") == "Key"), None)
    aliases = tuple(
        Alias(a["name"], a.get("locale"), bool(a.get("primary")), a.get("type")) for a in raw.get("aliases") or []
    )
    return MusicBrainzWork(
        id=raw["id"],
        title=raw.get("title") or "",
        disambiguation=raw.get("disambiguation") or "",
        type=raw.get("type"),
        key=key,
        languages=tuple(raw.get("languages") or ()),
        aliases=aliases,
        artists=tuple(artists),
        works=tuple(works),
    )
