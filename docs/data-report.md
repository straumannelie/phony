# Phony — Data report

The detail behind the README: how to run the pipeline, the data sources and their licences, and the data report with its figures, checks and known limits. The project's history is in [`history.md`](history.md); the decisions and the export contract are in [`data-pipeline.md`](data-pipeline.md).

## Running the pipeline

### Requirements
- [uv](https://docs.astral.sh/uv/). It installs Python 3.14 and the dev tools.
- The source data under `data/`, which is not versioned.
- A contact for the MusicBrainz User-Agent, needed only for downloads. Copy `.env.example` to `.env` and set `PHONY_CONTACT`.

### Pipeline
Every stage writes one file per composer under `data/build/`. A composer whose inputs and version have not changed is skipped. Raw MusicBrainz pages are append-only.

```sh
uv sync
uv run phony-data normalize                                 # Open Opus titles: form, key, instruments, catalogue numbers
uv run phony-data size --priority                           # one request per priority composer
uv run phony-data fetch --priority --include series-rels --include url-rels   # resumable download into data/raw/
uv run phony-data classify                                  # MusicBrainz works: work, part, version, arrangement...
uv run phony-data match                                     # Open Opus entries to MusicBrainz works (matcher 1.1, frozen)
uv run phony-data fetch-names                               # Wikidata name variants of the composers (5 requests, cached)
uv run phony-data export                                    # app export into data/build/export/
uv run phony-data check-export                              # export against its contract (errors fail, notes do not)
uv run phony-data sqlite                                    # read-only SQLite catalogue for the iOS app into data/build/sqlite/
uv run phony-data sqlite --install                          # same, then copy it into ios/Phony/Phony/Resources/ and write ios/catalogue.sha256
ios/verify_catalogue.sh                                     # installed database against the versioned digest (run by the Xcode build)
uv run phony-data check-sqlite                              # the database against the export, and the reference searches
uv run phony-data request-stats --minutes 5                 # throttled share of MusicBrainz requests
uv run pytest && uv run ruff check . && uv run ruff format --check . && uv run mypy && uv run phony-data check-export && uv run phony-data check-sqlite
```

To enrich one more composer:
1. Add its Open Opus ID to `config/priority_composers.toml`.
2. Run `size`, `fetch`, `classify`, `match`, `export` and `sqlite --install` again, and commit the new `ios/catalogue.sha256`.

The other composers' outputs and every identifier stay the same, and `tests/test_incremental.py` checks this. Human corrections go in `decisions/overrides.toml` (link, unlink, merge, unmerge, set a field with its source, record a key conflict), which the export applies last.

### Layout
- `src/phony_data/`: the pipeline. `tests/`: tests on real extracts, using their real IDs.
- `config/`: the priority composers, the catalogue-system registry, the MusicBrainz series mapped to catalogue systems, and the reference searches of the SQLite catalogue.
- `decisions/`: versioned human decisions (overrides, composer nationalities, precision labels).
- `docs/history.md`: overview. `docs/data-pipeline.md`: sources, decisions, stages and the export contract (6.8). `docs/product.md`: the product and the iOS architecture.
- `data/build/export/`: the generated export, ignored by git. It contains `manifest.json`, `composers.json`, `works/<composer_id>.json`, `search.json` and `redirects.json`.
- `data/build/sqlite/phony_catalogue.sqlite`: the read-only catalogue the iOS app bundles, generated from the export, ignored by git (`docs/data-pipeline.md` 6.10).
- `ios/`: `catalogue.sha256` (the expected digest of the bundled database, versioned), `verify_catalogue.sh` (the check the Xcode build runs) and `Phony/Phony/Resources/phony_catalogue.sqlite` (the installed copy, ignored by git).

## Data sources and licences
The code is under the MIT licence (`LICENSE`). The MIT licence covers the code only, not the data below, which keeps the licence of its source.

| Source | What Phony uses | Licence |
|---|---|---|
| [Open Opus](https://openopus.org) | Composers, works, genres, portrait URLs | Public domain ([CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/)): "API: GPL v3.0, Data: Public Domain" in the [official API repository](https://github.com/openopus-org/openopus_api), and "All Open Opus data is in the public domain and can be freely used" on openopus.org (checked on 2026-12-16). The GPL-3.0 API code is not used. No licence is stated for the portraits: they are linked, never copied. |
| [MusicBrainz](https://musicbrainz.org) | Work identities, parts, catalogue series, composition dates, keys, aliases | Core data [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Annotations, tags, genres and ratings (CC BY-NC-SA 3.0) are never downloaded. |
| [Wikipedia](https://www.wikipedia.org) | Composer biographies (export only, with their revision link and attribution; in 27 of them, punctuation orphaned at the start of a parenthesis is removed and `modified` is true) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| [Wikidata](https://www.wikidata.org) | Composer identifiers, dates, citizenships, name variants | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) |

The source data and the generated export are not in this repository. It contains only small extracts used by the tests (`tests/fixtures/`: Open Opus and MusicBrainz records, an extract of the export with Erik Satie's Wikipedia biography, and the openings of three other biographies, each with its revision link, attribution and CC BY-SA 4.0 licence) and versioned human decisions (`decisions/`) that cite Open Opus and MusicBrainz IDs and titles, Wikidata descriptions and one adjective per Wikipedia biography.

## V1 data report (2026-12-15)

### Counts
| | |
|---|---:|
| Composers | 220 (55 priority, 165 others) |
| Composers with a nationality | 220 (181 clear from the sources, 39 decided by Elie) |
| Open Opus entries | 25,195 |
| Works after duplicate redirects | 25,173 (22 redirects: 20 by rule, 2 by override) |
| Works linked to MusicBrainz | 7,080, all among the 55 (7,082 entries, 2 of them redirected): 6,342 confirmed by a series, 518 by catalogue number only, 222 checked by hand |
| Entries kept unlinked with candidates (`data/build/musicbrainz/unlinked_candidates.json`) | 2,160, all from other tiers or flagged for review |
| Key conflicts between sources (title key kept, conflict recorded) | 20 |
| Export size | 24 MB: work files 21 MB, `search.json` 3.1 MB (0.76 MB gzipped) |

A matcher link is accepted when the matcher found the work by catalogue number (tier 1) and raised no review flag. Each link carries `link_basis`, so the three kinds can be told apart later:
- `series_confirmed` (6,342): a MusicBrainz series on the target confirms one of its Open Opus catalogue numbers.
- `catalogue_only` (518): no series confirms the number. Elie accepted this risk on 2026-12-15, and every one of these links was then checked by hand (see Link checks).
- `manual_review` (222): a `[[link]]` override, checked by hand on the MusicBrainz record.

Respighi is the exception: his tier-1 matches without a series are not linked automatically, and each one is checked by hand (4 linked this way).

`decisions/overrides.toml` holds:
- 11 `[[unlink]]`: BWV 668 and 668a, Respighi P.89 and P.90, and 7 from the full `catalogue_only` review;
- 222 `[[link]]`: 184 from the manual review of Mahler, Ravel, Franck and Stravinsky, 5 corrections from the `catalogue_only` sample, 29 from the full `catalogue_only` review, and 4 Respighi links;
- 2 `[[merge]]`: Open Opus duplicates that point to the same MusicBrainz work.

### After the end-of-stage audit (2026-12-16)
The counts above are those of the V1 report. After the audit corrections (`docs/data-pipeline.md` 6.9) the export has:

| | |
|---|---:|
| Works after duplicate redirects | 25,150 (45 redirects: 41 by `duplicate_rule_v2`, which compares folded titles, 4 by override) |
| Works linked to MusicBrainz | 7,230: 6,295 `series_confirmed`, 511 `catalogue_only`, 424 `manual_review` |
| Entries kept unlinked with candidates | 2,033 |
| Key conflicts between sources | 22 |
| Linked works with movements / composition dates | 3,949 / 4,127 |
| Priority composers with at least one link | 55 of 55 (the nine without a link at the V1 report gained theirs from the review of popular works) |
| Composers without a death year | 7, with no date of death in Open Opus or Wikidata (Birtwistle, Rorem, Rihm and Gubaidulina now take theirs from Wikidata) |
| Export size | 26 MB: `search.json` 4.5 MB (0.79 MB gzipped), now with the composers' Wikidata name variants |

`decisions/overrides.toml` now holds 16 `[[unlink]]`, 426 `[[link]]`, 4 `[[merge]]`, 2 `[[set]]` and 1 `[[conflict]]`. `uv run phony-data check-export` passes with 0 errors.

The permanent identifier of every work is its Open Opus ID. Every enriched field is nullable, and `null` means unknown.

### Coverage per field
Share of works, not counting redirected entries.

| Field | 55 priority | 165 others |
|---|---:|---:|
| works | 10,685 | 14,488 |
| `subtitle` | 1,134 (11 %) | 637 (4 %) |
| `form` | 7,823 (73 %) | 7,866 (54 %) |
| `key` | 4,711 (44 %) | 2,930 (20 %) |
| `instruments` | 3,227 (30 %) | 4,735 (33 %) |
| `solo_instruments` | 564 (5 %) | 622 (4 %) |
| `catalogue_references` | 8,372 (78 %) | 6,144 (42 %) |
| `composition` | 4,012 (38 %) | 0 |
| `movements` | 3,820 (36 %) | 0 |
| `alternative_titles` | 5,743 (54 %) | 0 |
| `musicbrainz_id` | 7,080 (66 %) | 0 |
| `links` (IMSLP, Wikidata) | 4,771 (45 %) | 0 |

Among the 7,080 linked works, the coverage is:

| Field | Share |
|---|---:|
| `form` | 82 % |
| `alternative_titles` | 81 % |
| `links` | 67 % |
| `composition` | 57 % |
| `movements` | 54 % |
| `key` | 52 % |
| `instruments` | 31 % |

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
| Clean tier 1 without a series (`catalogue_only`), informative only | 50 drawn (seed 20261215) | **5 errors**, all relinked by override; 1 borderline case counted correct. Elie's stop threshold was more than 5. |
| The other `catalogue_only` links, one by one (2026-12-16) | all 509 | **36 errors**: 29 relinked and 7 unlinked by override |
| Respighi tier 1 without a series | all 4 | 4 correct, linked by override |
| Manual review of Mahler, Ravel, Franck and Stravinsky | every kept candidate (204 entries) | 184 linked by override, 20 left unlinked |

The three errors of the first check were:
- Tchaikovsky op. 19 no. 4: the cello version was linked to the piano original.
- Bruckner Symphony no. 1: a generic entry was linked to one edition.
- Sibelius op. 91b: a generic entry was linked to one arrangement.

The series restriction excludes all three.

The five errors of the `catalogue_only` check all link a generic entry to one version:
- Sibelius Scout March, op. 91b: an arrangement for 2 female voices instead of the original march.
- Tchaikovsky, Eugene Onegin: the German translation.
- Sibelius, En saga: the "original 1892 version" instead of the unqualified work.
- Bruckner, Symphony no. 9: von Einem's assembly of the Finale sketches.
- Beethoven, "Waldstein" Sonata: the "initial, unpublished version".

Each is now linked to the main entity by override. The borderline case is Tchaikovsky's Symphony no. 2, linked to its "original 1872 version", which is the root entity.

The 5 errors in 50 led to a review of the 509 other `catalogue_only` links, with the criteria of the manual review. It found 36 errors:
- **A generic entry linked to one version** (most of them): an original, preliminary or later version, or one edition. Each is relinked to the main entity, or to the version MusicBrainz marks standard or most common.
- **A whole work linked to a part, an excerpt, an overture or an arrangement**: relinked to the whole work.
- **Another work sharing the catalogue number or a different scoring**: relinked when the right work is clear, for example Franck op. 17 or Scarlatti K.96.
- **No clear target** (7 unlinked): Liszt S.208a for violin and piano, Elgar's Spanish Lady for string orchestra, Shostakovich's The First Echelon (MusicBrainz gives op. 99 to the Violin Concerto), Bach's St Luke Passion BWV 246 (linked to one chorale), Vivaldi's aria RV 712 (linked to the opera), Tchaikovsky's Valse sentimentale for violin and piano (several arrangements fit), and Albinoni's Concerto for trumpet and organ, op. 2 no. 2.

Over the 559 `catalogue_only` links, the two checks found 41 errors (7 %). The 518 that remain are all checked. Doubtful cases kept as correct include Albinoni works where the two sources name a different scoring but agree on number and key. These checks are not a statistical bound; formal precision measurement is deferred (`docs/data-pipeline.md` 6.9).

### Per composer (the 55)
The columns are:
- *Tier 1 clean*: tier-1 matches without a review flag.
- *Series confirmed*, *Catalogue only*, *Manual review*: links by `link_basis`, after the overrides.
- *Linked*: all links in the export.
- *Works with movements*: works that have movements, out of the composer's works.

No composer keeps fewer than half of their clean tier-1 matches.

| Composer | Entries | Tier 1 clean | Series confirmed | Catalogue only | Manual review | Linked | Works with movements |
|---|---:|---:|---:|---:|---:|---:|---:|
| Albinoni | 83 | 55 | 2 | 52 | 0 | 54 | 54 (65 %) |
| Bach | 981 | 797 | 792 | 2 | 0 | 794 | 315 (32 %) |
| Bartók | 105 | 79 | 77 | 2 | 0 | 79 | 74 (70 %) |
| Beethoven | 344 | 304 | 257 | 46 | 1 | 304 | 194 (56 %) |
| Berlioz | 60 | 28 | 17 | 11 | 0 | 28 | 11 (18 %) |
| Bizet | 45 | 2 | 0 | 1 | 1 | 2 | 1 (2 %) |
| Brahms | 160 | 146 | 138 | 8 | 0 | 146 | 125 (78 %) |
| Bruch | 44 | 27 | 26 | 1 | 0 | 27 | 18 (41 %) |
| Bruckner | 62 | 37 | 31 | 4 | 2 | 37 | 9 (15 %) |
| Chopin | 114 | 95 | 90 | 4 | 1 | 95 | 41 (36 %) |
| Couperin | 85 | 0 | 0 | 0 | 0 | 0 | 0 (0 %) |
| Debussy | 142 | 99 | 98 | 0 | 1 | 99 | 39 (27 %) |
| Dvořák | 153 | 124 | 117 | 6 | 1 | 124 | 89 (58 %) |
| Elgar | 174 | 70 | 62 | 7 | 0 | 69 | 43 (25 %) |
| Fauré | 127 | 100 | 90 | 9 | 1 | 100 | 44 (35 %) |
| Franck | 71 | 19 | 0 | 18 | 31 | 49 | 24 (34 %) |
| Gershwin | 68 | 0 | 0 | 0 | 0 | 0 | 0 (0 %) |
| Grieg | 153 | 108 | 106 | 0 | 2 | 108 | 55 (36 %) |
| Handel | 360 | 269 | 261 | 6 | 2 | 269 | 198 (55 %) |
| Haydn | 618 | 410 | 386 | 23 | 1 | 410 | 353 (57 %) |
| Holst | 79 | 54 | 51 | 3 | 0 | 54 | 31 (40 %) |
| Ives | 282 | 0 | 0 | 0 | 0 | 0 | 0 (0 %) |
| Khachaturian | 54 | 4 | 4 | 0 | 0 | 4 | 4 (7 %) |
| Lalo | 28 | 6 | 5 | 1 | 0 | 6 | 6 (21 %) |
| Liszt | 453 | 324 | 263 | 60 | 0 | 323 | 81 (18 %) |
| Mahler | 24 | 0 | 0 | 0 | 17 | 17 | 15 (62 %) |
| Mendelssohn | 267 | 113 | 103 | 9 | 1 | 113 | 90 (34 %) |
| Messiaen | 65 | 0 | 0 | 0 | 0 | 0 | 0 (0 %) |
| Mozart | 557 | 493 | 461 | 32 | 0 | 493 | 342 (62 %) |
| Mussorgsky | 64 | 0 | 0 | 0 | 0 | 0 | 0 (0 %) |
| Paganini | 149 | 85 | 72 | 12 | 1 | 85 | 58 (39 %) |
| Poulenc | 164 | 103 | 100 | 2 | 1 | 103 | 69 (42 %) |
| Prokofiev | 142 | 102 | 86 | 15 | 1 | 102 | 84 (59 %) |
| Puccini | 47 | 0 | 0 | 0 | 0 | 0 | 0 (0 %) |
| Pärt | 106 | 4 | 0 | 4 | 0 | 4 | 3 (3 %) |
| Rachmaninoff | 123 | 65 | 63 | 2 | 0 | 65 | 40 (33 %) |
| Ravel | 78 | 0 | 0 | 0 | 58 | 58 | 25 (32 %) |
| Respighi | 94 | 30 | 24 | 0 | 4 | 28 | 19 (20 %) |
| Rimsky-Korsakov | 81 | 21 | 17 | 4 | 0 | 21 | 13 (16 %) |
| Rossini | 158 | 0 | 0 | 0 | 0 | 0 | 0 (0 %) |
| Saint-Saëns | 168 | 100 | 94 | 5 | 1 | 100 | 52 (31 %) |
| Satie | 98 | 0 | 0 | 0 | 0 | 0 | 0 (0 %) |
| Scarlatti | 588 | 535 | 534 | 0 | 1 | 535 | 7 (1 %) |
| Schubert | 862 | 795 | 705 | 90 | 0 | 795 | 135 (16 %) |
| Schumann | 158 | 149 | 103 | 45 | 1 | 149 | 128 (81 %) |
| Scriabin | 84 | 71 | 71 | 0 | 0 | 71 | 49 (58 %) |
| Shostakovich | 164 | 110 | 105 | 4 | 0 | 109 | 86 (53 %) |
| Sibelius | 389 | 183 | 160 | 13 | 10 | 183 | 79 (20 %) |
| Strauss | 167 | 120 | 113 | 7 | 0 | 120 | 70 (42 %) |
| Stravinsky | 107 | 2 | 0 | 2 | 79 | 81 | 56 (53 %) |
| Tchaikovsky | 150 | 80 | 73 | 4 | 2 | 79 | 61 (41 %) |
| Verdi | 67 | 0 | 0 | 0 | 0 | 0 | 0 (0 %) |
| Vivaldi | 597 | 504 | 501 | 1 | 1 | 503 | 494 (83 %) |
| Wagner | 49 | 33 | 32 | 1 | 0 | 33 | 12 (24 %) |
| Weber | 88 | 54 | 52 | 2 | 0 | 54 | 24 (27 %) |
| **Total** | 10700 | 6909 | 6342 | 518 | 222 | 7082 | 3820 (36 %) |

Notes:
- **Mahler and Ravel** have no clean tier-1 match. All their links come from the manual review.
- **Franck**: 18 M. numbers are linked as `catalogue_only`; the manual review adds 30, and the `catalogue_only` review relinks op. 17.
- **Stravinsky**: 2 `catalogue_only` links (opus numbers) and 79 from the manual review.
- **Albinoni and Pärt** have no MusicBrainz series, so all their links are `catalogue_only`.
- **Respighi**: 2 tier-1 matches are unlinked by override (P.89, P.90) and 4 are checked links.
- *Linked* counts entries, so Ravel's Sonatine and Stravinsky's Three Little Songs, merged afterwards, count twice. *Manual review* also includes the relinks of the `catalogue_only` review.

Nine priority composers still have no link: Couperin, Gershwin, Ives, Messiaen, Mussorgsky, Puccini, Rossini, Satie and Verdi. None of them has a clean tier-1 match.

### Left unlinked after the manual review
For a generic entry, the review took the main entity, or the original from which MusicBrainz hangs the revisions. When the title or the Open Opus genre names a version, it took that version. These 20 entries were left unlinked:
- **Mahler (4)**
  - Lieder und Gesänge, vols 1 to 3: MusicBrainz has only the whole collection.
  - Symphony no. 6: MusicBrainz has three entities for the symphony, and none is clearly the main one.
- **Ravel (4)**
  - Pièce en forme de habanera and Kaddish, both "for violin and piano": several arrangements fit, and none is clear.
  - Sites auriculaires "for 2 pianos": MusicBrainz has only Hesketh's orchestration.
  - Trois chansons "for voice and piano": the MusicBrainz parts are a cappella madrigals, so the scoring disagrees.
- **Franck (4)**
  - L'Organiste Vol. 1, M. 41: listed twice in Open Opus, while MusicBrainz gives FWV 41 to only one group of seven pieces.
  - Grande fantaisie, op. 19: no MusicBrainz work has this title and number.
  - Redemption, genre Orchestral: MusicBrainz has the oratorio, plus its symphonic interlude as a part.
- **Stravinsky (8)**
  - Credo, Ave Maria and Pater noster: Russian or Slavonic originals and later Latin versions, and the entry does not say which.
  - Apollo: there are the 1928 original and the 1947 revision.
  - Capriccio: two editions exist, with no main entity.
  - Scherzo à la russe: there are versions for jazz band and for symphony orchestra.
  - Suite italienne: several arrangements exist.
  - Tango for chamber orchestra: MusicBrainz has only Günther's orchestration.

The review also found two Open Opus duplicates linked to the same MusicBrainz work. Their titles carry no catalogue number, so the rule did not merge them; they are merged by override:
- Ravel's Sonatine: 5086 redirects to 5113;
- Stravinsky's Three Little Songs: 22390 redirects to 22442 (K Catalog 16).

When MusicBrainz marks one version as standard or most common, that version is used. On this rule, the Symphonies of Wind Instruments (22464) now point to the 1947 revision, marked most common, instead of the 1920 original.

### Key conflicts to check
In each of these linked works, the key in the Open Opus title differs from the MusicBrainz key attribute. The export keeps the title key and records the conflict in `conflicts`. Each of these links should be checked later. Schubert's Marche militaire no. 1 has no MusicBrainz key attribute; its conflict, with the key in the MusicBrainz title, is recorded by a `[[conflict]]` override.

| Composer | Work | Title | Title key (kept) | MusicBrainz key | MusicBrainz work |
|---|---|---|---|---|---|
| Bruckner | 42 | Aequale no. 1 in C major, WAB 114 | C major | C minor | `6e80ea85-3734-44a1-b157-a26f1aa990d4` |
| Bruckner | 80 | Symphony no. 1 in C minor, WAB 101 | C minor | C major | `9a5af240-86cd-4043-9156-d2ef3134fdfa` |
| Paganini | 119 | Tarantella in A major, for violin and orchestra, MS76 | A major | A minor | `1e7af0e6-4c2e-4aad-a4b6-0f4078295f92` |
| Paganini | 178 | Violin Concerto no. 1 in E flat major, op. 6, MS21 | E-flat major | D major | `86f174b7-2b36-4807-aa07-a730c20e7bf8` |
| Franck | 1190 | Piano Trio no. 2 in B flat major, op. 1, M.2 | B-flat major | B-flat minor | `c54e4392-238e-4ccb-b983-c534530ffe53` |
| Albinoni | 2160 | 12 Concerti a cinque in C minor, op. 10, no. 11 | C minor | C major | `23c63f12-8af6-4038-bd60-143d46502982` |
| Saint-Saëns | 3773 | Violin Concerto no. 1 in A minor, op. 20 | A minor | A major | `31c32292-cc70-4cda-8caf-3395302b957b` |
| Saint-Saëns | 3808 | Morceau de concert in F minor, for horn and orchestra, op. 94 | F minor | F major | `992fb6a7-9663-4443-9c61-570e11f1605b` |
| Shostakovich | 3932 | Cello Concerto no. 2 in G major, op. 126 | G major | G minor | `4f38cdbc-4821-4487-9bf4-62e42dc3914c` |
| Handel | 6385 | Sonata with double keys in G minor, HWV.579 | G minor | G major | `3b7f1217-e733-4393-83cb-98842f726a82` |
| Tchaikovsky | 7514 | Souvenir de Florence, op. 70 | D major | D minor | `8251f675-8ee2-3ec7-9d82-ae96d2515563` |
| Bach | 9622 | Trio Sonata no. 2 in C major, BWV.526 | C major | C minor | `32b45443-2be1-4559-a95f-7eeb670f07ca` |
| Vivaldi | 11698 | Violin Sonata in D minor, RV.11 | D minor | D major | `6aeec62e-0ead-46af-8604-a49484d50aea` |
| Mendelssohn | 16595 | Symphony no. 5 in D minor, op. 107, "Reformation" | D minor | D major | `2d78bb1b-2c08-4b30-a398-90f707a92212` |
| Mendelssohn | 16784 | Concert Piece no. 1 in F major, op. 113 | F major | F minor | `f0fcd344-1e9d-44a1-8380-87f192766334` |
| Schubert | 21449 | Marche militaire no. 1 in D flat major | D-flat major | D major (title) | `183d925e-2e1d-3ca1-8d68-80951e0c19c9` |
| Sibelius | 21784 | Rondo in D major, for viola and piano, JS 162 | D major | D minor | `80ec423a-a42d-4778-aa74-67135f6736c7` |
| Sibelius | 21786 | Piano Trio in D minor, JS 209 | D minor | D major | `9ea3a128-4436-4f2e-8a2d-64002a3910f9` |
| Dvořák | 22316 | String Quartet no. 5 in F minor, op. 9 | F minor | F major | `9942ce7a-6f7a-4aee-8bcc-fe0dc081629b` |
| Dvořák | 22367 | Gavotte in G major, for 3 violins, B.164 | G major | G minor | `a14103ad-ffc6-4948-9908-6f0fca580639` |
| Haydn | 25788 | String Quartet in D major, Hob.III:43, no. 35, op. 42 | D major | D minor | `30dc2817-c536-43ff-8600-8ac168d55ea4` |
| Haydn | 25983 | Keyboard Trio in A flat major, Hob.XV:14 | A-flat major | A-flat minor | `55ca716a-ae9c-4303-9340-0a92e49b3cbb` |

### Composer nationality
`decisions/composer_nationalities.toml` gives one English demonym per composer, for all 220, with its source and the evidence behind it. The value comes from the adjective in the first sentence of the Wikipedia biography. When that sentence has none, it comes from the Wikidata description. In both cases it is checked against the Wikidata citizenships.
- 181 cases are clear from the sources.
- 39 were decided by Elie. The rule: the nationality of the country where the composer trained, usually the country of origin, unless a usage is massively established. A composer who arrived somewhere as a child takes that country.

The Franco-Flemish school (Dufay, Josquin, Lassus, Obrecht, Ockeghem) is `Franco-Flemish`, and every English composer is `English`. Composer instruments and birthplaces are not exported.

### Known limits
- **Links come from tier 1 or from the manual review.** For the other 51 composers, matches by title, form or key are left unlinked with their candidates kept, and so is everything flagged for review.
- **`catalogue_only` links have no series confirmation.** All 559 were checked by hand and 41 corrected, so the 518 that remain are checked links; doubtful cases were kept, and `link_basis` lets them be found again.
- **Respighi's Pedarra numbers sometimes differ between Open Opus and MusicBrainz.** P.89 and P.90 name different works in each source, so every Respighi link without a series is checked by hand.
- **Left for a V2:**
  - links beyond tier 1 for the other 51 composers;
  - Stravinsky's K numbers: the "K Catalog" series is now mapped to Kirchmeyer, but Open Opus titles carry no K number.
- **Versions:** an Open Opus entry that names a version can still be linked to the main work when MusicBrainz has no matching version. The checks found one such case (Sibelius op. 96).
- **Alternative titles** are MusicBrainz titles and aliases. They are for search only, because some aliases are recording-style names.
- **Instruments** come from Open Opus titles and the ensemble convention, or else from the MusicBrainz title. No other source is used.
- **Composition dates** come only from the MusicBrainz composer relation, and **movements** only from the MusicBrainz parts of linked works.
- **Duplicates** are merged by rule only for identical titles that carry a catalogue number (20 redirects), and by override for two works found in the review. Other duplicates stay as separate entries.
- **Pilot pages:** the six pilot composers were downloaded a second time with `series-rels`. Their earlier pages (193 files) are kept unchanged, with the same SHA-256 before and after.
- **No archive:** the dated archive of `data/` planned before the bulk download was not made.
