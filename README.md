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
- `decisions/`: versioned human decisions (overrides, composer nationalities, precision labels).
- `docs/data-pipeline.md`: sources, decisions, stages and the export contract (6.8). `docs/product.md`: the product.
- `data/build/export/`: the generated export, ignored by git. It contains `manifest.json`, `composers.json`, `works/<composer_id>.json`, `search.json` and `redirects.json`.

## V1 data report (2026-12-15)

### Counts
| | |
|---|---:|
| Composers | 220 (55 priority, 165 others) |
| Composers with a nationality | 220 (181 clear from the sources, 39 decided by Elie) |
| Open Opus entries | 25,195 |
| Works after duplicate redirects | 25,175 (20 redirects) |
| Works linked to MusicBrainz | 6,342, all among the 55 |
| Entries kept unlinked with candidates (`data/build/musicbrainz/unlinked_candidates.json`) | 2,907: 563 clean tier 1 without a series number, 2,344 from other tiers or flagged for review |
| Key conflicts between sources (title key kept, conflict recorded) | 15 |
| Export size | 23 MB: work files 20 MB, `search.json` 3.0 MB (0.75 MB gzipped) |

A work is linked to MusicBrainz only when all three conditions hold:
- the matcher found it by catalogue number (tier 1);
- it has no review flag;
- a MusicBrainz series on the target confirms one of its Open Opus catalogue numbers.

Overrides in `decisions/overrides.toml` remove four of these links (BWV 668/668a, Respighi P.89 and P.90).

The permanent identifier of every work is its Open Opus ID. Every enriched field is nullable, and `null` means unknown.

### Coverage per field
Share of works, not counting redirected entries.

| Field | 55 priority | 165 others |
|---|---:|---:|
| works | 10,687 | 14,488 |
| `subtitle` | 1,134 (11 %) | 637 (4 %) |
| `form` | 7,735 (72 %) | 7,866 (54 %) |
| `key` | 4,680 (44 %) | 2,930 (20 %) |
| `instruments` | 3,220 (30 %) | 4,735 (33 %) |
| `solo_instruments` | 564 (5 %) | 622 (4 %) |
| `catalogue_references` | 8,312 (78 %) | 6,144 (42 %) |
| `composition` | 3,545 (33 %) | 0 |
| `movements` | 3,371 (32 %) | 0 |
| `alternative_titles` | 5,179 (48 %) | 0 |
| `musicbrainz_id` | 6,342 (59 %) | 0 |
| `links` (IMSLP, Wikidata) | 4,269 (40 %) | 0 |

Among the 6,342 linked works, the coverage is:

| Field | Share |
|---|---:|
| `form` | 82 % |
| `alternative_titles` | 82 % |
| `links` | 67 % |
| `composition` | 56 % |
| `key` | 54 % |
| `movements` | 53 % |
| `instruments` | 30 % |

The 165 other composers have only the Open Opus fields.

### Link checks
Every check below compares the links with the MusicBrainz records by hand.

| Check | Sample | Result |
|---|---|---|
| Clean tier 1 among the 49 non-pilot composers | 100 drawn (seed 20261215) | 3 errors: refused |
| Same, restricted to numbers confirmed by a MusicBrainz series | 100 drawn | 1 error (Sibelius op. 96, counted to be safe): accepted |
| Scarlatti, after the fix for catalogue numbers written without a dot | 30 drawn | 0 errors |
| Links added by the table that maps a series to its catalogue | Wagner 32 and Grieg 53 (all); Mozart 15 of 77 | 0 errors |
| Single-letter catalogues read without a dot, numbers compared without leading zeros | all 19 new links | 2 errors, both Respighi; both unlinked by override, so the remaining 17 are all checked |

The three errors of the first check were:
- Tchaikovsky op. 19 no. 4: the cello version was linked to the piano original.
- Bruckner Symphony no. 1: a generic entry was linked to one edition.
- Sibelius op. 91b: a generic entry was linked to one arrangement.

The series restriction excludes all three. These checks are not a statistical bound; formal precision measurement is deferred (`docs/data-pipeline.md` 6.9).

### Per composer (the 55)
The columns are:
- *Tier 1 clean*: tier-1 matches without a review flag, counted before the series restriction.
- *No series*: clean tier-1 matches left unlinked because no MusicBrainz series confirms the number.
- *Linked*: links in the export, after the overrides.
- *Kept*: the share of clean tier-1 matches that are linked.
- *Works with movements*: works that have movements, out of the composer's works.

⚠ marks a composer who loses more than half of their tier-1 links.

| Composer | Entries | Tier 1 clean | No series | Linked | Kept | Works with movements |
|---|---:|---:|---:|---:|---:|---:|
| Albinoni ⚠ | 83 | 55 | 53 | 2 | 4 % | 2 (2 %) |
| Bach | 981 | 797 | 3 | 792 | 99 % | 313 (32 %) |
| Bartók | 105 | 79 | 2 | 77 | 97 % | 73 (70 %) |
| Beethoven | 344 | 304 | 47 | 257 | 85 % | 150 (44 %) |
| Berlioz | 60 | 28 | 11 | 17 | 61 % | 6 (10 %) |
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
| Respighi | 94 | 30 | 4 | 24 | 80 % | 16 (17 %) |
| Rimsky-Korsakov | 81 | 21 | 4 | 17 | 81 % | 10 (12 %) |
| Rossini | 158 | 0 | 0 | 0 | – | 0 (0 %) |
| Saint-Saëns | 168 | 100 | 6 | 94 | 94 % | 49 (29 %) |
| Satie | 98 | 0 | 0 | 0 | – | 0 (0 %) |
| Scarlatti | 588 | 535 | 1 | 534 | 100 % | 7 (1 %) |
| Schubert | 862 | 795 | 90 | 705 | 89 % | 110 (13 %) |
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
| Weber | 88 | 54 | 2 | 52 | 96 % | 23 (26 %) |
| **Total** | 10700 | 6909 | 563 | 6342 | 92 % | 3371 (32 %) |

Why the ⚠ composers lose their links:
- **Albinoni and Pärt**: their MusicBrainz works carry no series.
- **Franck**: Open Opus numbers his works in M. (Mohr), while the MusicBrainz series is FWV.
- **Stravinsky**: the series is named "K Catalog", which does not say which catalogue it is, so it is not mapped.
- **Bizet**: his two tier-1 matches have no series.

These four cases are left for a V2.

Eleven priority composers have no clean tier-1 match at all: Couperin, Gershwin, Ives, Mahler, Messiaen, Mussorgsky, Puccini, Ravel, Rossini, Satie and Verdi.

### Key conflicts to check
In each of these linked works, the key in the Open Opus title differs from the MusicBrainz key attribute. The export keeps the title key and records the conflict in `conflicts`. Each of these links should be checked later.

| Composer | Work | Title | Title key (kept) | MusicBrainz key | MusicBrainz work |
|---|---|---|---|---|---|
| Bruckner | 42 | Aequale no. 1 in C major, WAB 114 | C major | C minor | `6e80ea85-3734-44a1-b157-a26f1aa990d4` |
| Paganini | 119 | Tarantella in A major, for violin and orchestra, MS76 | A major | A minor | `1e7af0e6-4c2e-4aad-a4b6-0f4078295f92` |
| Saint-Saëns | 3773 | Violin Concerto no. 1 in A minor, op. 20 | A minor | A major | `31c32292-cc70-4cda-8caf-3395302b957b` |
| Shostakovich | 3932 | Cello Concerto no. 2 in G major, op. 126 | G major | G minor | `4f38cdbc-4821-4487-9bf4-62e42dc3914c` |
| Handel | 6385 | Sonata with double keys in G minor, HWV.579 | G minor | G major | `3b7f1217-e733-4393-83cb-98842f726a82` |
| Tchaikovsky | 7514 | Souvenir de Florence, op. 70 | D major | D minor | `8251f675-8ee2-3ec7-9d82-ae96d2515563` |
| Bach | 9622 | Trio Sonata no. 2 in C major, BWV.526 | C major | C minor | `32b45443-2be1-4559-a95f-7eeb670f07ca` |
| Vivaldi | 11698 | Violin Sonata in D minor, RV.11 | D minor | D major | `6aeec62e-0ead-46af-8604-a49484d50aea` |
| Mendelssohn | 16595 | Symphony no. 5 in D minor, op. 107, "Reformation" | D minor | D major | `2d78bb1b-2c08-4b30-a398-90f707a92212` |
| Mendelssohn | 16784 | Concert Piece no. 1 in F major, op. 113 | F major | F minor | `f0fcd344-1e9d-44a1-8380-87f192766334` |
| Sibelius | 21784 | Rondo in D major, for viola and piano, JS 162 | D major | D minor | `80ec423a-a42d-4778-aa74-67135f6736c7` |
| Sibelius | 21786 | Piano Trio in D minor, JS 209 | D minor | D major | `9ea3a128-4436-4f2e-8a2d-64002a3910f9` |
| Dvořák | 22316 | String Quartet no. 5 in F minor, op. 9 | F minor | F major | `9942ce7a-6f7a-4aee-8bcc-fe0dc081629b` |
| Dvořák | 22367 | Gavotte in G major, for 3 violins, B.164 | G major | G minor | `a14103ad-ffc6-4948-9908-6f0fca580639` |
| Haydn | 25983 | Keyboard Trio in A flat major, Hob.XV:14 | A-flat major | A-flat minor | `55ca716a-ae9c-4303-9340-0a92e49b3cbb` |

### Composer nationality
`decisions/composer_nationalities.toml` gives one English demonym per composer, for all 220, with its source and the evidence behind it. The value comes from the adjective in the first sentence of the Wikipedia biography. When that sentence has none, it comes from the Wikidata description. In both cases it is checked against the Wikidata citizenships.
- 181 cases are clear from the sources.
- 39 were decided by Elie. The rule: the nationality of the country where the composer trained, usually the country of origin, unless a usage is massively established. A composer who arrived somewhere as a child takes that country.

The Franco-Flemish school (Dufay, Josquin, Lassus, Obrecht, Ockeghem) is `Franco-Flemish`, and every English composer is `English`. Composer instruments and birthplaces are not exported.

### Known limits
- **Only tier 1 is linked.** Matches by title, form or key are left unlinked, with their candidates kept, and so is everything flagged for review.
- **Respighi's Pedarra numbers sometimes differ between Open Opus and MusicBrainz**: P.89 and P.90 name different works in each source. Every future Respighi link must be checked by hand.
- **Left for a V2:**
  - Franck: Open Opus uses M. numbers, while the MusicBrainz series uses FWV.
  - Albinoni and Pärt: MusicBrainz has no series for their works.
  - Stravinsky: the "K Catalog" series is not mapped.
- **Versions:** an Open Opus entry that names a version can still be linked to the main work when MusicBrainz has no matching version. The checks found one such case (Sibelius op. 96).
- **Alternative titles** are MusicBrainz titles and aliases. They are for search only, because some aliases are recording-style names.
- **Instruments** come from Open Opus titles and the ensemble convention, or else from the MusicBrainz title. No other source is used.
- **Composition dates** come only from the MusicBrainz composer relation, and **movements** only from the MusicBrainz parts of linked works.
- **Duplicates** are merged only for identical titles that carry a catalogue number (20 redirects). Other duplicates stay as separate entries.
- **Pilot pages:** the six pilot composers were downloaded a second time with `series-rels`. Their earlier pages (193 files) are kept unchanged, with the same SHA-256 before and after.
- **No archive:** the dated archive of `data/` planned before the bulk download was not made.
