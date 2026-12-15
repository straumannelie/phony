# Phony

Phony is a private, mobile-first classical-music discovery journal for one listener. This repository holds its data pipeline. It builds a catalogue with provenance from four sources: the Open Opus catalogue (220 composers, 25,195 work entries), Wikipedia and Wikidata composer data, and MusicBrainz work data. The app reads a generated export. Building the app itself is the next milestone (`docs/product.md`).

## Requirements
- [uv](https://docs.astral.sh/uv/). It installs Python 3.14 and the dev tools.
- The source data under `data/`, which is not versioned.
- A contact for the MusicBrainz User-Agent, needed only for downloads. Copy `.env.example` to `.env` and set `PHONY_CONTACT`.

## Pipeline
Every stage writes one file per composer under `data/build/`. A composer whose inputs and version have not changed is skipped. Raw MusicBrainz pages are append-only.

```sh
uv sync
uv run phony-data normalize                                 # Open Opus titles: form, key, instruments, catalogue numbers
uv run phony-data size --priority                           # one request per priority composer
uv run phony-data fetch --priority --include series-rels --include url-rels   # resumable download into data/raw/
uv run phony-data classify                                  # MusicBrainz works: work, part, version, arrangement...
uv run phony-data match                                     # Open Opus entries to MusicBrainz works (matcher 1.1, frozen)
uv run phony-data export                                    # app export into data/build/export/
uv run phony-data request-stats --minutes 5                 # throttled share of MusicBrainz requests
uv run pytest && uv run ruff check . && uv run ruff format --check . && uv run mypy
```

To enrich one more composer:
1. Add its Open Opus ID to `config/priority_composers.toml`.
2. Run `size`, `fetch`, `classify`, `match` and `export` again.

The other composers' outputs and every identifier stay the same, and `tests/test_incremental.py` checks this. Human corrections go in `decisions/overrides.toml` (link, unlink, merge, unmerge, set a field with its source), which the export applies last.

## Layout
- `src/phony_data/`: the pipeline. `tests/`: tests on real extracts, using their real IDs.
- `config/`: the priority composers, the catalogue-system registry, and the MusicBrainz series mapped to catalogue systems.
- `decisions/`: versioned human decisions (overrides, precision labels).
- `docs/data-pipeline.md`: sources, decisions, stages and the export contract (6.8). `docs/product.md`: the product.
- `data/build/export/`: the generated export, ignored by git. It contains `manifest.json`, `composers.json`, `works/<composer_id>.json`, `search.json` and `redirects.json`.

## V1 data report (2026-12-15)

### Counts
| | |
|---|---:|
| Composers | 220 (55 priority, 165 others) |
| Open Opus entries | 25,195 |
| Works after duplicate redirects | 25,175 (20 redirects) |
| Works linked to MusicBrainz | 6,325, all among the 55 |
| Entries kept unlinked with candidates (`data/build/musicbrainz/unlinked_candidates.json`) | 2,924: 573 clean tier 1 without a series number, 2,351 from other tiers or flagged for review |
| Key conflicts between sources (key left empty, conflict recorded) | 15 |
| Export size | 23 MB: work files 20 MB, `search.json` 3.0 MB (0.75 MB gzipped) |

A work is linked only under three conditions:
- the matcher found it by catalogue number (tier 1);
- it carries no review flag;
- a MusicBrainz series on the target confirms one of its Open Opus catalogue numbers.

Every permanent identifier is an Open Opus ID. Every enriched field is nullable, and `null` means unknown.

### Coverage per field
Share of works, not counting redirected entries.

| Field | 55 priority | 165 others |
|---|---:|---:|
| works | 10,687 | 14,488 |
| `subtitle` | 1,134 (11 %) | 637 (4 %) |
| `form` | 7,732 (72 %) | 7,866 (54 %) |
| `key` | 4,664 (44 %) | 2,930 (20 %) |
| `instruments` | 3,219 (30 %) | 4,735 (33 %) |
| `solo_instruments` | 564 (5 %) | 622 (4 %) |
| `catalogue_references` | 8,312 (78 %) | 6,144 (42 %) |
| `composition` | 3,536 (33 %) | 0 |
| `movements` | 3,361 (31 %) | 0 |
| `alternative_titles` | 5,166 (48 %) | 0 |
| `musicbrainz_id` | 6,325 (59 %) | 0 |
| `links` (IMSLP, Wikidata) | 4,262 (40 %) | 0 |

Among the 6,325 linked works, the coverage is:

| Field | Share |
|---|---:|
| `form` | 82 % |
| `alternative_titles` | 82 % |
| `links` | 67 % |
| `composition` | 56 % |
| `movements` | 53 % |
| `key` | 53 % |
| `instruments` | 30 % |

For the 165 other composers, only the Open Opus fields are filled.

### Link check
- **First check: refused, 3 errors.** I drew 100 clean tier-1 links at random among the 49 non-pilot composers (seed 20261215) and checked them against the MusicBrainz records.
  - Tchaikovsky op. 19 no. 4: the entry is the cello version, the link is the piano original.
  - Bruckner Symphony no. 1: the entry is generic, the link is one edition.
  - Sibelius op. 91b: the entry is generic, the link is one arrangement.
- **Restriction:** links were limited to numbers that a MusicBrainz series confirms. None of the three errors passes this restriction.
- **Second check: accepted, 1 error in 100.** Sibelius "3 Pieces, op. 96" is orchestral in Open Opus, while MusicBrainz has only the piano set; it was counted as an error to be safe.
- **Scarlatti, after its fix:** 30 links drawn at random, all correct.
- **Links added through the series table:** all Wagner (32) and Grieg (53) links were checked, plus 15 of the 77 Mozart links. No error.
- **What these checks do not give:** they are not a statistical bound. Formal precision measurement is deferred (`docs/data-pipeline.md` 6.9).

### Per composer (the 55)
The columns are:
- *Tier 1 clean*: tier-1 matches without a review flag, before the series restriction.
- *No series*: clean tier-1 matches left unlinked because no MusicBrainz series confirms the number.
- *Linked*: links in the export. Bach also has two links removed by override (BWV 668/668a).
- *Kept*: the share of clean tier-1 matches that are linked.
- *Works with movements*: works that have movements, out of the composer's works.

A ⚠ marks a composer who loses more than half of their tier-1 links.

| Composer | Entries | Tier 1 clean | No series | Linked | Kept | Works with movements |
|---|---:|---:|---:|---:|---:|---:|
| Albinoni ⚠ | 83 | 55 | 53 | 2 | 4 % | 2 (2 %) |
| Bach | 981 | 797 | 3 | 792 | 99 % | 313 (32 %) |
| Bartók | 105 | 79 | 2 | 77 | 97 % | 73 (70 %) |
| Beethoven | 344 | 304 | 47 | 257 | 85 % | 150 (44 %) |
| Berlioz | 60 | 27 | 10 | 17 | 63 % | 6 (10 %) |
| Bizet ⚠ | 45 | 2 | 2 | 0 | 0 % | 0 (0 %) |
| Brahms | 160 | 146 | 8 | 138 | 95 % | 117 (73 %) |
| Bruch | 44 | 27 | 1 | 26 | 96 % | 18 (41 %) |
| Bruckner | 62 | 37 | 6 | 31 | 84 % | 7 (11 %) |
| Chopin | 114 | 95 | 5 | 90 | 95 % | 41 (36 %) |
| Couperin | 85 | 0 | 0 | 0 | – | 0 (0 %) |
| Debussy | 142 | 99 | 1 | 98 | 99 % | 38 (27 %) |
| Dvořák | 153 | 124 | 7 | 117 | 94 % | 83 (54 %) |
| Elgar | 174 | 70 | 8 | 62 | 89 % | 40 (23 %) |
| Fauré | 127 | 100 | 10 | 90 | 90 % | 43 (34 %) |
| Franck ⚠ | 71 | 19 | 19 | 0 | 0 % | 0 (0 %) |
| Gershwin | 68 | 0 | 0 | 0 | – | 0 (0 %) |
| Grieg | 153 | 108 | 2 | 106 | 98 % | 53 (35 %) |
| Handel | 360 | 269 | 8 | 261 | 97 % | 190 (53 %) |
| Haydn | 618 | 410 | 24 | 386 | 94 % | 331 (54 %) |
| Holst | 79 | 54 | 3 | 51 | 94 % | 30 (38 %) |
| Ives | 282 | 0 | 0 | 0 | – | 0 (0 %) |
| Khachaturian | 54 | 4 | 0 | 4 | 100 % | 4 (7 %) |
| Lalo | 28 | 6 | 1 | 5 | 83 % | 5 (18 %) |
| Liszt | 453 | 324 | 61 | 263 | 81 % | 66 (15 %) |
| Mahler | 24 | 0 | 0 | 0 | – | 0 (0 %) |
| Mendelssohn | 267 | 113 | 10 | 103 | 91 % | 83 (31 %) |
| Messiaen | 65 | 0 | 0 | 0 | – | 0 (0 %) |
| Mozart | 557 | 493 | 32 | 461 | 94 % | 318 (57 %) |
| Mussorgsky | 64 | 0 | 0 | 0 | – | 0 (0 %) |
| Paganini | 149 | 85 | 13 | 72 | 85 % | 47 (32 %) |
| Poulenc | 164 | 103 | 3 | 100 | 97 % | 66 (40 %) |
| Prokofiev | 142 | 102 | 16 | 86 | 84 % | 72 (51 %) |
| Puccini | 47 | 0 | 0 | 0 | – | 0 (0 %) |
| Pärt ⚠ | 106 | 4 | 4 | 0 | 0 % | 0 (0 %) |
| Rachmaninoff | 123 | 65 | 2 | 63 | 97 % | 38 (31 %) |
| Ravel | 78 | 0 | 0 | 0 | – | 0 (0 %) |
| Respighi ⚠ | 94 | 25 | 15 | 10 | 40 % | 8 (9 %) |
| Rimsky-Korsakov | 81 | 21 | 4 | 17 | 81 % | 10 (12 %) |
| Rossini | 158 | 0 | 0 | 0 | – | 0 (0 %) |
| Saint-Saëns | 168 | 100 | 6 | 94 | 94 % | 49 (29 %) |
| Satie | 98 | 0 | 0 | 0 | – | 0 (0 %) |
| Scarlatti | 588 | 535 | 1 | 534 | 100 % | 7 (1 %) |
| Schubert | 862 | 794 | 90 | 704 | 89 % | 110 (13 %) |
| Schumann | 158 | 149 | 46 | 103 | 69 % | 88 (56 %) |
| Scriabin | 84 | 71 | 0 | 71 | 100 % | 49 (58 %) |
| Shostakovich | 164 | 110 | 5 | 105 | 95 % | 83 (51 %) |
| Sibelius | 389 | 183 | 23 | 160 | 87 % | 75 (19 %) |
| Strauss | 167 | 120 | 7 | 113 | 94 % | 66 (40 %) |
| Stravinsky ⚠ | 107 | 2 | 2 | 0 | 0 % | 0 (0 %) |
| Tchaikovsky | 150 | 80 | 7 | 73 | 91 % | 57 (38 %) |
| Verdi | 67 | 0 | 0 | 0 | – | 0 (0 %) |
| Vivaldi | 597 | 504 | 3 | 501 | 99 % | 492 (83 %) |
| Wagner | 49 | 33 | 1 | 32 | 97 % | 12 (24 %) |
| Weber | 88 | 52 | 2 | 50 | 96 % | 21 (24 %) |
| **Total** | 10700 | 6900 | 573 | 6325 | 92 % | 3361 (31 %) |

Why the ⚠ composers lose their links:
- **Albinoni and Pärt:** the MusicBrainz works carry no series.
- **Franck:** Open Opus numbers in M. (Mohr), while the MusicBrainz series is FWV.
- **Respighi:** the series writes `P. 016` and Open Opus `P.16`; leading zeros are not compared.
- **Stravinsky:** the "K Catalog" series is not mapped, because its name does not say which catalogue it is.
- **Bizet:** two tier-1 matches without a series.

Eleven priority composers have no clean tier-1 match at all, so no link: Couperin, Gershwin, Ives, Mahler, Messiaen, Mussorgsky, Puccini, Ravel, Rossini, Satie and Verdi.

### Known limits
- Only tier 1 is linked. Title, form and key matches are left unlinked, with their candidates kept, and so is everything flagged for review.
- MusicBrainz writes some single-letter catalogues without a dot, and the registry does not read them yet: Saint-Saëns R (112 titles), Schubert D (48), Mozart K (26), Weber J (19), Debussy L (12), Respighi P (11). Scarlatti's K and L are read since the fix.
- An Open Opus entry that names a version can still be linked to the main work when MusicBrainz has no matching version. The checks found one such case (Sibelius op. 96).
- Alternative titles are MusicBrainz titles and aliases. They are for search only: some aliases are recording-style names.
- Instruments come from Open Opus titles and the ensemble convention, or else from the MusicBrainz title. No complementary source is used.
- Composition dates come only from the MusicBrainz composer relation. Movements come only from the MusicBrainz parts of linked works.
- Duplicates are merged only for identical titles that carry a catalogue number (20 redirects). Other duplicates remain as separate entries.
- Six pilot composers were first downloaded without `series-rels` and fetched again with it. Their earlier pages (193 files) are kept unchanged, with the same SHA-256 before and after; the new pages went to a separate directory.
- The dated archive of `data/` planned before the bulk download was not made.
