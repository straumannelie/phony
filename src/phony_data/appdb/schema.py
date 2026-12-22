SCHEMA_VERSION = 2
TOKENIZER = "unicode61 remove_diacritics 2"

DEFAULT_SOURCES = {
    "title": "openopus",
    "genre": "openopus",
    "subtitle": "openopus",
    "form": "openopus_text_rule_v2",
    "key": "openopus_text_rule_v2",
    "solo_instruments": "openopus_text_rule_v2",
    "composition": "musicbrainz_composer_relation_dates",
    "movements": "musicbrainz_parts",
    "musicbrainz_type": "musicbrainz_type",
    "musicbrainz_id": "musicbrainz_matcher_1.1_tier_1",
}
NOT_CARRIED = ("links", "alternative_titles")

STOP_WORDS = frozenset(
    {
        "an",
        "and",
        "for",
        "of",
        "the",
        "with",
        "au",
        "aux",
        "avec",
        "de",
        "des",
        "du",
        "et",
        "la",
        "le",
        "les",
        "pour",
        "sur",
        "das",
        "dem",
        "den",
        "der",
        "die",
        "fur",
        "mit",
        "und",
        "von",
        "zu",
    }
)

DDL = f"""
CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID;

CREATE TABLE composers (
    num INTEGER PRIMARY KEY,
    id TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL,
    complete_name TEXT NOT NULL,
    birth_year INTEGER,
    death_year INTEGER,
    epoch TEXT,
    nationality TEXT,
    portrait_url TEXT,
    priority INTEGER NOT NULL,
    entries INTEGER NOT NULL,
    works INTEGER NOT NULL,
    linked_works INTEGER NOT NULL,
    wikidata_id TEXT,
    name_variants TEXT,
    biography_text TEXT,
    biography_source_url TEXT,
    biography_revision_url TEXT,
    biography_attribution TEXT,
    biography_license TEXT,
    biography_license_url TEXT,
    biography_modified INTEGER
);

CREATE TABLE composer_musicbrainz_artists (
    composer_id TEXT NOT NULL REFERENCES composers(id),
    list_order INTEGER NOT NULL,
    musicbrainz_artist_id TEXT NOT NULL,
    PRIMARY KEY (composer_id, list_order)
) WITHOUT ROWID;

CREATE TABLE works (
    num INTEGER PRIMARY KEY,
    id TEXT NOT NULL UNIQUE,
    composer_id TEXT NOT NULL REFERENCES composers(id),
    title TEXT NOT NULL,
    subtitle TEXT,
    genre TEXT NOT NULL,
    popular INTEGER NOT NULL,
    recommended INTEGER NOT NULL,
    redirect_to TEXT REFERENCES works(id),
    form TEXT,
    key_tonic TEXT,
    key_mode TEXT,
    composition_begin TEXT,
    composition_end TEXT,
    musicbrainz_id TEXT,
    link_basis TEXT,
    musicbrainz_type TEXT
);
CREATE INDEX works_by_composer ON works (composer_id, redirect_to);

CREATE TABLE work_sources (
    work_id TEXT NOT NULL REFERENCES works(id),
    field TEXT NOT NULL,
    source TEXT NOT NULL,
    PRIMARY KEY (work_id, field)
) WITHOUT ROWID;

CREATE TABLE work_instruments (
    work_id TEXT NOT NULL REFERENCES works(id),
    list_order INTEGER NOT NULL,
    name TEXT NOT NULL,
    source TEXT NOT NULL,
    PRIMARY KEY (work_id, list_order)
) WITHOUT ROWID;

CREATE TABLE work_solo_instruments (
    work_id TEXT NOT NULL REFERENCES works(id),
    list_order INTEGER NOT NULL,
    name TEXT NOT NULL,
    PRIMARY KEY (work_id, list_order)
) WITHOUT ROWID;

CREATE TABLE work_catalogue_references (
    work_id TEXT NOT NULL REFERENCES works(id),
    list_order INTEGER NOT NULL,
    system TEXT NOT NULL,
    label TEXT NOT NULL,
    number TEXT NOT NULL,
    sub_number TEXT,
    alternates TEXT NOT NULL,
    display TEXT NOT NULL,
    source TEXT NOT NULL,
    PRIMARY KEY (work_id, list_order)
) WITHOUT ROWID;

CREATE TABLE movements (
    work_id TEXT NOT NULL REFERENCES works(id),
    list_order INTEGER NOT NULL,
    position INTEGER,
    title TEXT NOT NULL,
    kind TEXT,
    musicbrainz_id TEXT NOT NULL,
    PRIMARY KEY (work_id, list_order)
) WITHOUT ROWID;

CREATE TABLE work_conflicts (
    work_id TEXT NOT NULL REFERENCES works(id),
    conflict_order INTEGER NOT NULL,
    field TEXT NOT NULL,
    value_order INTEGER NOT NULL,
    value TEXT NOT NULL,
    source TEXT NOT NULL,
    PRIMARY KEY (work_id, conflict_order, value_order)
) WITHOUT ROWID;

CREATE TABLE redirects (
    from_id TEXT PRIMARY KEY REFERENCES works(id),
    to_id TEXT NOT NULL REFERENCES works(id),
    reason TEXT NOT NULL,
    source TEXT NOT NULL
) WITHOUT ROWID;

CREATE TABLE catalogue_prefixes (
    prefix TEXT NOT NULL,
    canonical TEXT NOT NULL,
    PRIMARY KEY (prefix, canonical)
) WITHOUT ROWID;

CREATE TABLE search_stop_words (word TEXT PRIMARY KEY) WITHOUT ROWID;

CREATE TABLE work_search (
    num INTEGER PRIMARY KEY REFERENCES works(num),
    title TEXT NOT NULL,
    catalogue_tokens TEXT NOT NULL,
    keywords TEXT NOT NULL,
    movements TEXT NOT NULL
);

CREATE VIRTUAL TABLE works_fts USING fts5(
    title, catalogue_tokens, keywords,
    content='work_search', content_rowid='num', tokenize='{TOKENIZER}'
);

CREATE VIRTUAL TABLE movements_fts USING fts5(
    keywords, movements, content='work_search', content_rowid='num', tokenize='{TOKENIZER}'
);

CREATE VIRTUAL TABLE composers_fts USING fts5(
    name, complete_name, name_variants,
    content='composers', content_rowid='num', tokenize='{TOKENIZER}'
);
"""
