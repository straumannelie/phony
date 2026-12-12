# Phony — data engineering handoff

Date: 2026-12-12. Written for Claude Code working in `~/Developer/phony`.

This document carries over an audit of the repository and the decisions Elie took the same day. Every number below was measured on the real files unless it is marked *estimate* or *prototype*. Once its content has been migrated into `CLAUDE.md` and `docs/` (roadmap step 1), delete this file.

## 1. Mission

Finish the data engineering of Phony V1 before any frontend work.

Phony is Elie's private, mobile-first classical-music discovery journal, in the spirit of Letterboxd. His product spec draft is in `docs/product-spec.draft.md`. Read it: it constrains the data model (one personal record per work, favourite movements, To Listen, uniform random daily discovery over undiscovered entries, search by form and instrument).

Done means roadmap steps 1 to 14 (section 7) are complete. Missing metadata is acceptable. Wrong or invented metadata is not.

Guiding principle: rich data, simple interface. Robust and maintainable, without over-engineering. Getting to a usable V1 quickly matters; data reliability matters more.

## 2. Working rules

- **Language.** Talk to Elie in French. Code, technical docs, commit messages and application data stay in English.
- **Autonomy.** Work through the roadmap without asking for confirmation. Stop only at the gates in section 9. Elie wants to intervene on ambiguous cases and musical judgement calls, not on routine steps.
- **Never invent metadata.** Unknown stays `null`. Do not convert a missing value into a claim. Do not fill gaps from general knowledge of the repertoire; every value must trace to a source record.
- **Frozen paths.** Treat these as read-only: `scripts/*.py`, `data/processed/**`, `data/normalized/**`, `data/enriched/**`, `data/musicbrainz/pilot/**`. They are the reproducible baseline. `data/raw/**` is append-only: new cache files may be added, existing ones are never edited or deleted. New code goes in a package, new outputs in new directories.
- **Code quality.** Strict typing, tests on business logic, Ruff, mypy in strict mode, a recent stable Python. Elie prefers code without comments: names, types, tests and `docs/` carry the explanation. Keep diffs and commits small.
- **Real data in tests.** Fixtures are small extracts of the real files with their real IDs. No fictitious catalogue.
- **Privacy and secrets.** No secrets, personal configuration or absolute home paths in git. The MusicBrainz contact comes from the environment variable `PHONY_CONTACT` (see section 9, gate G0).
- **No external side effects.** No push to a remote, no cloud project, no deployment, no sign-up. Ask before installing system-level software.
- **Honest reporting.** State which checks actually ran and their results. Never claim a test, a database load or a verification that did not happen.

## 3. Repository state (verified)

No git repository, no `README`, no `CLAUDE.md`. Before this handoff the repository held only `scripts/` and `data/` (195 MB). The handoff added two files: `HANDOFF.md` and `docs/product-spec.draft.md`.

**Scripts** (stdlib only, Python 3.9 style, no tests, no type hints):

| File | Role |
| --- | --- |
| `fetch_openopus.py` | Downloads Open Opus into `data/raw/openopus_detailed/`, writes `data/processed/` |
| `normalize_catalog.py` | Text rules v1 (form, instruments, key, catalogue references), writes `data/normalized/` |
| `enrich_composers.py` | Wikidata and Wikipedia enrichment with cache in `data/raw/wikimedia_cache/` |
| `repair_composers.py` | 30 reviewed Wikidata identities (`OVERRIDES`), makes a backup before writing |
| `fetch_musicbrainz.py` | Browses MusicBrainz works per artist, caches pages, exact-title audit |

**Data:**

- `data/raw/openopus.json`, `data/raw/openopus_detailed/` (10 epoch files, 219 work files), `data/raw/mozart_works.json` (Mozart, id 196, is read from this file; there is no `works_196.json`).
- `data/raw/wikimedia_cache/`: 861 files, 114 MB.
- `data/raw/musicbrainz/pages/<artist_mbid>/<offset>.json`: 70 pages, 24 MB. Each page has `work-count`, `work-offset`, `works`. Request used: `/ws/2/work?artist=<mbid>&limit=100&offset=N&fmt=json&inc=aliases+artist-rels+work-rels`.
- `data/normalized/composers.json` (220), `works.json` (25,195 entries, 22 fields, unique string IDs, valid composer links), `normalization_report.json`, `duplicate_candidates.json`.
- `data/enriched/composers.json`: 220 of 220 matched, each with biography, Wikipedia attribution, Wikidata ID and MusicBrainz artist ID. `data/enriched/trial/` is not the full catalogue. `composer_repair_report.json` contains an absolute backup path with the user name.
- `data/musicbrainz/pilot/`: `catalogues/{196,198,218}.json` (pretty-printed copies of the raw pages, 22 MB, redundant), `match_candidates.json`, `musicbrainz_report.json`.

`normalize_catalog.py` is deterministic: re-running it into a temporary directory reproduces the four files of `data/normalized/` byte for byte. Use that as a regression check.

The Mac's tooling was not inspected (the audit ran in a Linux sandbox with Python 3.10). Check Python, uv, git, Docker and psql yourself.

## 4. Audit findings

### 4.1 Open Opus and normalization v1

- Coverage over the 25,195 entries: form 51.6%, instruments 28.3%, solo instruments 4.6%, key 24.8%, work number 7.2%, catalogue references 47.8%. `composition_year` and `duration_minutes` are null everywhere.
- Catalogue-reference coverage by Open Opus epoch: Classical 84%, Early Romantic 69%, Baroque 66%, Romantic 60%, Late Romantic 44%, 20th Century 35%, Post-War 8%, Renaissance 2%, 21st Century 2%, Medieval 0%.
- **Helm bug.** The `H.` rule is scoped by short name and lists `Bach`, which is J.S. Bach (id 87). C.P.E. Bach (id 192, short name `Bach, C.P.E.`) gets no `H.` reference: 296 Helm numbers are lost. Scope catalogue systems by composer ID, not by name.
- **Missing systems.** A rough scan for unparsed catalogue-like tokens found about 3,300 mentions (some false positives). Largest groups: `H` C.P.E. Bach 296, `SV` Monteverdi 229, `BuxWV` Buxtehude 183, `T.` Pachelbel 163, `TrV` R. Strauss 151, `H.` Charpentier 149, `MS` Paganini 136, `B.` Tartini 118, `R.` Liszt 112, `W` Gesualdo 101, `JS` Sibelius 97, `P.` Respighi 90, `FS` Nielsen 86, `CW`/`W` J.C. Bach about 110, `P.` Dowland 81, `MB` Byrd 75 and Gibbons 53, `J.` Weber 71, `EG` Grieg 68, `KiV` Busoni 67, `H.` Granados 61, `WAB` Bruckner 59, `C.` Biber 52, `WWV` Wagner 48, `LWV` Lully 47, `H.` Field 47, `SF` B. Marcello 46, `M.` Janequin 45, `H.` Berlioz 45, `M.` Szymanowski 41, `JB` Smetana 34, `G.` Falla 26, `Hess` Beethoven 20, `DLR` Granados 20, `SwWV` Sweelinck 17, `S.` Hummel 16. Re-derive this list systematically; treat it as a starting point.
- **Same letter, different catalogue.** `K.` is Köchel for Mozart and Kirkpatrick for D. Scarlatti; `L.` is Lesure for Debussy and Longo for Scarlatti; `H.`, `P.`, `M.`, `B.`, `S.`, `W.` each cover several catalogues. A system identity must be composer-scoped.
- **Case matters.** 31 TWV numbers differ only by case (`55:A4` is not `55:a4`). Hoboken numbers also carry meaningful case. Preserve case everywhere; normalise only whitespace and punctuation.
- About 670 titles contain a tonic without a mode ("in D"). v1 extracts nothing. Do not infer the mode.
- 3,400 source titles have stray whitespace. `source_title` keeps the original; keep doing that.
- Instruments are only those written in the title. "Piano Trio no. 3 in D minor" yields `["Piano"]`, and a string quartet yields nothing.
- Duplicate candidates: 204 groups with identical folded title (459 entries); 97 groups are identical on title, subtitle and genre; 50 groups span two genres (for example Stage and Orchestral), which may be an opera and its suite rather than a duplicate.
- 349 groups of entries share an identical reference list within one composer. Many are distinct pieces of one opus (Albéniz, "Chant d'amour, op. 202" and "Mallorca, op. 202"). A shared reference is not evidence of duplication.

### 4.2 Composer enrichment

- 190 strict automatic matches, 30 reviewed overrides. 13 birth or death year discrepancies between Open Opus and Wikidata are retained, not overwritten.
- Four composers carry two MusicBrainz artist IDs: Dowland (102), Lassus (88), Borodin (43), Gounod (29). None is in the V1 selection. Verify which ID is correct before ever browsing them.

### 4.3 MusicBrainz pilot (Mozart 196, Elgar 198, Khachaturian 218)

- 6,807 works cached: 5,541, 801 and 465. The fetch needed 109 HTTP requests for 70 pages, so 39 retries at a 1.15 s interval. The cause was not logged.
- Structure, in the order Mozart, Elgar, Khachaturian:
  - entries with a parent (`parts`, backward): 3,901, 471, 285;
  - arrangements (work relation or arranger-type artist relation): 1,213, 238, 38;
  - top-level originals (direct composer credit, no parent, not an arrangement): 1,099, 200, 143.
- Relation directions: `parts` forward means the current work is the whole; backward means it is a part. `arrangement` and `orchestration` backward mean the current work is derived from the target. Also present: `other version`, `revision of`, `based on`, `medley`, `musical quotation`.
- Artist relations present: `composer` (its `begin`/`end` hold composition dates), `arranger`, `instrument arranger`, `orchestrator`, `reconstructed by`, `revised by`, `previous attribution`, `librettist`, `lyricist`, `translator`, `dedication`, `commissioned`, `premiere`.
- `parts` attributes over 9,404 relation entries: none 5,517, `movement` 3,049, `number` 690, `part of collection` 78, `act` 70. Most parts carry no attribute, so `ordering-key` and title structure are needed.
- Hierarchy depth reaches 3. Mozart has 17 multi-parent works and 29 parents outside his browse result.
- MusicBrainz `type` is set on 953 of 6,807 works (14%). A `Key` attribute exists on 1,070. Works have no duration and no structured instrumentation.
- Composition dates on the composer relation of top-level originals: 409 of 1,099, 116 of 200, 122 of 143.
- Noise exists: pop songs crediting Mozart as composer ("鹿児島パラダイス", "Dreams of Fireflies (on a Christmas Night)", "Mozart Piano Sonata in B-flat" typed `Song`), entries disambiguated "catch-all for arrangements", cadenzas by other composers.
- The pages were fetched without `series-rels` (catalogue series) and `url-rels` (Wikidata, IMSLP links).

### 4.4 Matching baseline

- Current matcher (exact folded title or alias): 125 unique, 32 ambiguous, 628 unmatched out of 785. Only 49 unique matches have `movement` parts. At least 4 of the 125 point at arrangement entries.
- Cause: the two sources title works differently. Open Opus writes "Symphony no. 16 in C major, K.128"; MusicBrainz writes "Concerto for Piano no. 20 in D minor, K. 466".
- *Prototype*, throwaway and unvalidated: matching on catalogue number first gave 549 unique of 785 (70%), 207 of them with `movement` parts. By composer: Mozart 441 of 557 by reference, Elgar 101 of 174, Khachaturian 7 of 54. This shows the potential, not the precision.
- Open Opus side: Mozart 557 of 557 entries have a K number, Elgar 84 of 174 an opus, Khachaturian 6 of 54.

### 4.5 Real hard cases to keep as regression fixtures

Find the IDs in the data by title.

- Double Köchel numbering: "String Quartet no. 1 in G major, K.80" against "Quartet for Strings no. 1 in G major, K. 73f/80 …" and a separate "1st version, 3 movements, 1770" entry.
- Completions: "Rondo for Piano and Orchestra in A major, K.386" against a fragment and three completions or reconstructions.
- Number only in a movement title: "Symphony in D major, K.161" against "Symphony no. 50 in D major, K. 141a".
- Same title, arrangement twin: "Serenade for Winds in C minor, K.388" against the original and a "for wind quintet" entry.
- Sloppy number parsing: "Violin Sonata no. 12 in G major, K.27" must not hit "Fugue in C minor, K. Anh. H 12,12 / 626b"; "Grabmusik, K.42" must not hit "Sonata Movement in C, K. 42 (Fr 1771a)".
- Orphan movements with Italian titles and no parent relation ("Concerto per corno e orchestra n.1 in re maggiore K 412: II. Rondò").
- Translated title: "The Abduction from the Seraglio, K.384" against "Die Entführung aus dem Serail, K. 384".
- Open Opus entry that is itself an arrangement: "Piano Concerto in G major, K.107 no. 2" (after J.C. Bach).
- Items of a collection: Elgar "Ave verum, op. 2, no. 1", "3 Bavarian Dances, op. 27b", "Scenes from the Bavarian Highlands … op. 27a".
- Shared opus, different entities: "Salut d'amour, op. 12" (two Open Opus entries) against "Salut d’amour (opus 12)" and a "for violin and piano" entry; "Sursum Corda … op. 11" against "Offertoire, op. 11".
- Sources disagree on key: Khachaturian "Symphony no. 2, in A minor" (Open Opus) against "Symphony no. 2 “The Bell” in E minor, op. 56" (MusicBrainz); "Trio for Clarinet, Violin, and Piano in G minor" against "Trio in C minor for B-flat Clarinet, Violin and Piano, op. 30".
- Versions: "Gayane" against "Gayaneh, op. 50" and the revised "op. 89".
- Loose titles: "Masquerada", "The Battle of Stalingrad" (film music op. 74 or suite op. 74a), "Sonata-pesnya, for viola" against "Sonata-Song for viola solo, op. 107".

## 5. Scope decisions for V1 (Elie, final)

- Phony keeps all 220 composers, all 25,195 entries (before duplicate resolution), the composer biographies and metadata, and every product feature for every composer.
- Normalization v2 applies to all 25,195 entries (local processing, no requests).
- Deep enrichment through MusicBrainz is limited to the 55 priority composers of section 6. The other 165 can follow in later updates, one composer at a time.
- The pilot is extended with J.S. Bach (87), Schubert (183) and Pärt (5). Existing data for Mozart, Elgar and Khachaturian is kept. No Renaissance pilot.
- Durations and premiere dates are postponed. No per-recording requests.
- Precision target: at least 98% for automatically accepted matches, measured on an independent, representative sample. Lower but reliable coverage beats high coverage with errors.
- Duplicates are merged non-destructively (section 8.8).
- The pipeline must be incremental (section 8.9). This is a hard requirement.
- Metadata priorities, in order: (1) reliable identification of the composition, (2) form, (3) instruments and solo instruments, (4) movements, identified and ordered, (5) catalogue references and opus, (6) year or period of composition, (7) key, (8) other relevant metadata.

## 6. Priority composers (55 Open Opus IDs)

The selection is defined by ID. Names are informative. Epochs stay those of the catalogue (Beethoven, Schubert, Paganini, Weber and Rossini are "Early Romantic" there). All 55 have exactly one MusicBrainz artist ID. Together they hold 10,700 of the 25,195 entries (42.5%).

```json
[
  {"openopus_id": "87", "name": "Johann Sebastian Bach"},
  {"openopus_id": "98", "name": "Antonio Vivaldi"},
  {"openopus_id": "67", "name": "George Frideric Handel"},
  {"openopus_id": "97", "name": "Domenico Scarlatti"},
  {"openopus_id": "27", "name": "Tomaso Albinoni"},
  {"openopus_id": "128", "name": "François Couperin"},
  {"openopus_id": "196", "name": "Wolfgang Amadeus Mozart"},
  {"openopus_id": "208", "name": "Franz Joseph Haydn"},
  {"openopus_id": "145", "name": "Ludwig van Beethoven"},
  {"openopus_id": "183", "name": "Franz Schubert"},
  {"openopus_id": "147", "name": "Felix Mendelssohn"},
  {"openopus_id": "152", "name": "Frédéric Chopin"},
  {"openopus_id": "129", "name": "Robert Schumann"},
  {"openopus_id": "80", "name": "Johannes Brahms"},
  {"openopus_id": "197", "name": "Franz Liszt"},
  {"openopus_id": "189", "name": "Antonín Dvořák"},
  {"openopus_id": "79", "name": "Pyotr Ilyich Tchaikovsky"},
  {"openopus_id": "184", "name": "Max Bruch"},
  {"openopus_id": "2", "name": "Anton Bruckner"},
  {"openopus_id": "77", "name": "Gustav Mahler"},
  {"openopus_id": "138", "name": "Richard Wagner"},
  {"openopus_id": "162", "name": "Edvard Grieg"},
  {"openopus_id": "45", "name": "Camille Saint-Saëns"},
  {"openopus_id": "53", "name": "Gabriel Fauré"},
  {"openopus_id": "12", "name": "César Franck"},
  {"openopus_id": "175", "name": "Hector Berlioz"},
  {"openopus_id": "186", "name": "Jean Sibelius"},
  {"openopus_id": "188", "name": "Sergei Rachmaninoff"},
  {"openopus_id": "181", "name": "Modest Mussorgsky"},
  {"openopus_id": "68", "name": "Georges Bizet"},
  {"openopus_id": "59", "name": "Edouard Lalo"},
  {"openopus_id": "118", "name": "Nikolai Rimsky-Korsakov"},
  {"openopus_id": "35", "name": "Giuseppe Verdi"},
  {"openopus_id": "3", "name": "Niccolò Paganini"},
  {"openopus_id": "168", "name": "Carl Maria von Weber"},
  {"openopus_id": "60", "name": "Gioachino Rossini"},
  {"openopus_id": "146", "name": "Giacomo Puccini"},
  {"openopus_id": "105", "name": "Claude Debussy"},
  {"openopus_id": "57", "name": "Maurice Ravel"},
  {"openopus_id": "198", "name": "Edward Elgar"},
  {"openopus_id": "46", "name": "Dmitri Shostakovich"},
  {"openopus_id": "185", "name": "Sergei Prokofiev"},
  {"openopus_id": "190", "name": "Igor Stravinsky"},
  {"openopus_id": "218", "name": "Aram Khachaturian"},
  {"openopus_id": "125", "name": "Béla Bartók"},
  {"openopus_id": "217", "name": "Charles Ives"},
  {"openopus_id": "202", "name": "Francis Poulenc"},
  {"openopus_id": "171", "name": "Richard Strauss"},
  {"openopus_id": "104", "name": "Erik Satie"},
  {"openopus_id": "150", "name": "Olivier Messiaen"},
  {"openopus_id": "75", "name": "Gustav Holst"},
  {"openopus_id": "18", "name": "Alexander Scriabin"},
  {"openopus_id": "173", "name": "Ottorino Respighi"},
  {"openopus_id": "136", "name": "George Gershwin"},
  {"openopus_id": "5", "name": "Arvo Pärt"}
]
```

Near-homonyms that are **not** selected: C.P.E. Bach (192), J.C. Bach (109), Alessandro Scarlatti (65), Johann Strauss Jr (165), Webern (6).

Facts about the selection under v1: catalogue references 71.6%, form 57.8%, instruments 25.3%. Fourteen selected composers have no parsed reference at all: Bruckner, Couperin, Gershwin, Ives, Mahler, Messiaen, Mussorgsky, Puccini, Ravel, Respighi, Rossini, Satie, Verdi, Wagner. For them matching rests on titles, so expect lower coverage. 50 of the 204 exact-title duplicate groups are in the selection. Scriabin carries a retained birth-year discrepancy (1872 Open Opus, 1871 Wikidata).

## 7. Roadmap

1. Technical base and documentation.
2. Normalization v2 of the whole Open Opus catalogue.
3. Local classification of the MusicBrainz entries already downloaded.
4. Matching v2.
5. Targeted pilot extension (Bach, Schubert, Pärt).
6. Precision measurement and validation.
7. Comparison of MusicBrainz retrieval strategies.
8. Request-volume estimate for the 55 composers.
9. Download and enrichment of the 55 priority catalogues.
10. Careful duplicate resolution.
11. Final catalogue for the 220 composers.
12. PostgreSQL schema, deterministic identifiers, import files.
13. Real database load test.
14. Final quality and completeness report.
15. Start of application development (not part of this handoff).

## 8. Specifications

### 8.1 Technical base (step 1)

- `git init` locally. First commit: the legacy scripts as received and the `.gitignore`.
- Versioned: package source, tests, legacy `scripts/`, `docs/`, `CLAUDE.md`, `README.md`, project config and lockfile, `.env.example`, small configuration files (the priority list, the catalogue-system registry), and everything a human or a verification pass decided (gold labels, review decisions, duplicate decisions).
- Ignored: `data/raw/`, `data/processed/`, `data/normalized/`, `data/enriched/`, `data/musicbrainz/`, all new derived outputs, `.env`, virtual environments, tool caches, `.DS_Store`.
- The rule behind this: human decisions are versioned, machine outputs are reproducible and ignored. Since caches live only on disk, make a dated archive of `data/` outside the repository before step 9.
- Python package with a `src/` layout, one CLI entry point with subcommands, `pyproject.toml`, Ruff, mypy strict, pytest. Use the newest stable Python available and uv if present. Runtime dependencies: standard library first; add one only with a stated reason.
- `CLAUDE.md`: short. Project one-liner, the non-negotiable rules of section 2, the current milestone, real commands, pointers to the docs, the gates.
- `docs/product.md`: from Elie's draft (product, agreed scope, navigation, design, architecture, next stage). In that draft the "Existing project" inventory and the "First implementation milestone (current task)" section are outdated: the frontend milestone becomes the next milestone, after this one.
- `docs/data-pipeline.md`: from this handoff (sources, stages, provenance model, matching tiers, state model, decisions, commands).
- `README.md`: what the project is and the commands that really work.
- Source attribution to document: Open Opus (verify its licence before any public distribution), Wikipedia text with revision link and CC BY-SA 4.0, Wikidata, MusicBrainz. MusicBrainz core data is CC0; its annotations, tags, genres and ratings are CC BY-NC-SA 3.0, so do not ingest those.

### 8.2 Normalization v2 (step 2)

- New module and new output directory. v1 files stay untouched. Stamp records with the rules version.
- A registry of catalogue systems, scoped by composer ID, each with a stable system key, a display label and a parsing pattern. Confirm what each prefix designates from a reliable source before naming it. If unsure, keep the raw prefix and mark the system unverified.
- Parse a reference into system, number (verbatim, case preserved), sub-number within an opus, alternates (double numbering such as `K. 73f/80`, `Anh.` numbers) and the raw text.
- Fix the Helm scoping, add the missing systems, starting with those that concern the 55.
- Key: store tonic and mode separately; a tonic without a mode keeps a null mode.
- Instruments from text stay labelled as text-derived. Proposed addition: for a short whitelist of standard ensembles (string quartet, string trio, piano trio, piano quartet, piano quintet), add the conventional instruments with a distinct provenance `ensemble_convention`, so they can be filtered out. Elie can veto this at G1.
- Deliver a v1 to v2 comparison: coverage per field, overall, for the 55, per epoch, with samples of changed values. Unit-test the rules on real titles, including every case of section 4.1.

### 8.3 MusicBrainz local model and classification (step 3)

- Read the raw pages directly. Do not reproduce the pretty-printed `catalogues/` copies.
- Classify each work, with the evidence for the decision: `work` (top-level original), `part` with a part type (`movement`, `act`, `number`, `section`, `unknown`), `collection`, `arrangement`, `version` (revision, other version, completion, reconstruction), `noise`.
- Extract per work: parsed catalogue references from title and aliases (same registry as 8.2), MusicBrainz `type`, `Key` attribute, composition dates from the composer relation, ordered children, aliases with locale, disambiguation.
- Keep the hierarchy to depth 3. Handle multi-parent parts and parents missing from the composer's result without crashing or guessing.

### 8.4 Matching v2 (step 4)

- Candidates come only from the same composer's MusicBrainz catalogue, among works that credit that artist as composer.
- Tiers, from strongest to weakest:
  1. catalogue reference equality (composer-scoped system, number, alternates);
  2. opus plus number within the opus;
  3. form plus ordinal number plus instrumentation, with key as support;
  4. title and alias similarity (folded tokens, form lexicon across languages, MusicBrainz aliases), with a strict threshold and a required margin over the runner-up.
- Vetoes: conflicting numbers in the same catalogue system, conflicting ordinal numbers, a candidate classified `arrangement`, `noise` or a version by another hand, unless the Open Opus entry is itself that arrangement.
- Key is a soft signal only, because the sources disagree on real works (section 4.5).
- Target kind depends on the Open Opus entry: a whole work matches a `work` or `collection`; an item of a collection may match a `part` of that collection; nothing matches a `movement` unless the entry is clearly a single movement.
- When candidates are linked to each other by version or revision relations, choose the original only if the chain is unambiguous, and record that choice. Otherwise the entry is `ambiguous`.
- Two Open Opus entries landing on the same MusicBrainz work are flagged for review. That is either a duplicate or a matching error; decide with other evidence.
- Output per entry: status (`matched_auto`, `matched_reviewed`, `ambiguous`, `unmatched`), tier, the evidence (which fields agreed, which conflicted), the remaining candidates, and the matcher version.
- The baseline to beat is section 4.4.

### 8.5 Precision measurement (step 6, and again after step 9)

- **Development set**: the six pilot composers (196, 198, 218, 87, 183, 5). Rules may be tuned on them. Figures measured here are indicative and support the go or no-go at G1.
- **Independent validation**: after step 9, draw a stratified random sample (fixed seed; strata by tier and epoch) from the 49 composers that were never used for tuning. This sample decides which tiers are accepted automatically in the final catalogue.
- **Acceptance rule per tier**: the one-sided 95% upper bound of the error rate (exact binomial) must be at most 2%. That means 0 errors in 150 samples, at most 1 in 240, or at most 2 in 315. A tier that fails is demoted to review and does not enter the catalogue as accepted.
- **Labelling**: do it yourself, by independent verification. A separate pass (a subagent with a fresh context) receives the Open Opus entry and the composer's MusicBrainz candidates, without the matcher's answer, and finds the right work or concludes there is none, using reliable sources (the MusicBrainz work page, published work lists, IMSLP, Wikipedia). It records the evidence. Disagreements with the matcher are adjudicated; what remains truly ambiguous goes to Elie in one batch with concise context.
- Version the gold labels. Report precision with its interval, coverage per composer and per tier, movement coverage, and the list of source conflicts.

### 8.6 Retrieval strategy and volume (steps 5, 7, 8, 9)

- **Network.** Earlier sessions could not reach musicbrainz.org; Elie's own Terminal can. Test from Claude Code first (section 10). If it is blocked, give Elie the exact resumable command to run himself.
- **Volume, estimate.** Pilot ratios are 4.6 to 9.9 MusicBrainz works per Open Opus entry. Applied to 10,700 entries: about 49,000 to 106,000 works, so 500 to 1,060 pages of 100, of which 70 are already cached. Opera composers (Verdi, Wagner, Puccini, Rossini, Handel) probably exceed the pilot ratios. A sizing pass replaces this estimate with exact numbers: one request per composer with `limit=1` returns `work-count`; 55 requests, about one minute.
- **Strategies to compare, with a preliminary view:**
  - *API browse with pagination*: already implemented, cached, resumable, naturally per composer and therefore incremental. Expected total well under an hour. Preferred unless sizing says otherwise.
  - *JSON dumps*: one archive per entity type, one JSON document per line in web-service format, with aliases and most relationships. No rate limit, but the work archive covers every work in MusicBrainz and must be stream-filtered; its size was not checked. Probably excessive for 55 composers; reconsider when extending to all 220.
  - *Selective retrieval*: browsing cannot filter server-side by work kind, and movements, which are the bulk, are needed. No real gain expected.
  - *Cache reuse*: keep the 70 existing pages as they are.
- **Extended includes.** Decide with one test request (one page with `series-rels` and `url-rels` added) whether they bring real signal: catalogue series numbers as confirmation, Wikidata links as a door to structured instrumentation. If yes, re-fetching the 70 pilot pages costs about two minutes. Key the cache by artist ID and include signature so the old pages are preserved.
- **Client requirements**: User-Agent `Phony/<version> (<contact>)`; at least 1.2 s between requests (the documented ceiling is one call per second); log the HTTP status of every attempt, and widen the interval if the retries turn out to be throttling; backoff honouring `Retry-After`; atomic writes; a consistency check against `work-count`; a manifest per composer (time, include set, count, pages, complete flag); compressed new cache files; never delete cache.
- The pilot extension (Bach, Schubert, Pärt) is approved: size them, then fetch. The remaining composers wait for G1.

### 8.7 Enrichment, provenance and conflicts (step 9)

- Each enriched field of a work carries its source, method and confidence. Suggested sources: `openopus` (verbatim), `openopus_text_rule_v2`, `musicbrainz` (structured field), `musicbrainz_text_rule` (parsed from a MusicBrainz title or disambiguation), `ensemble_convention`, `manual`. Define a small confidence scale and document it.
- When sources disagree, keep every observation, choose the displayed value by a documented precedence, and flag the conflict. Historical or musicological divergences are preserved, never flattened. Source fields are never overwritten.
- Form: v2 text rules, MusicBrainz `type` where present, parsed MusicBrainz titles.
- Instruments and solo instruments: MusicBrainz has no complete structured instrumentation. Use titles, aliases and disambiguations carefully. Study a complementary source only if it brings a significant gain cheaply: the one candidate is Wikidata through MusicBrainz URL relations, in batched requests. Measure its coverage on the pilot before building anything. No IMSLP scraping.
- Movements: ordered by `ordering-key`, with the part type, the part-specific title and the full MusicBrainz title. Exclude parts that belong to arrangements or versions by other hands.
- Composition: start and end from the composer relation, kept at the precision given.
- Key: tonic and mode from each source.
- Durations and premiere dates: not in V1.

### 8.8 Duplicates (step 10)

- Every Open Opus entry keeps a permanent identifier forever. A merge is a redirect from one entry to a surviving one, stored with its reason, its evidence, who or what decided, and when. It can be reverted by removing the redirect. Nothing is deleted.
- Choose the survivor by a deterministic documented rule. Once published, a survivor does not change without an explicit migration.
- Evidence must be combined. The same MusicBrainz work alone is a trigger for review, not proof. A shared catalogue reference alone is not evidence. Distinguish true duplicates from arrangements, variants, movements, collections and distinct pieces sharing a reference.
- When unsure, leave the entries distinct.
- Personal data must survive: user records point at permanent identifiers; if two merged entries could both carry user records, never resolve that automatically.

### 8.9 Incremental pipeline (all steps)

Adding a composer later must require no re-download of existing catalogues, no reprocessing of other composers, no database rebuild, no identifier change and no risk to Elie's ratings, notes and discovery records.

- The priority list is a small versioned configuration file of Open Opus IDs. Adding an ID and running one command enriches that composer only.
- Artifacts are partitioned per composer and stages are idempotent. A stage is skipped when its inputs and its version are unchanged.
- A simple state record per composer (for example `not_selected`, `selected`, `fetched`, `classified`, `matched`, `validated`, `published`, with counts, dates and pipeline version) and an `enrichment_status` per work (`source_only` for works that only have normalization v2, then the statuses of 8.4). A `status` command prints it.
- Identifiers are deterministic and derive only from source keys (UUIDv5 with a fixed namespace, for example from `openopus:work:<id>`), never from enrichment results.
- Database loads are upserts keyed on those identifiers. Catalogue tables are separate from user tables. A row that user data may reference is superseded, not deleted.
- Add an automated test of the scenario: enrich one more composer, then assert that other composers' outputs are byte-identical, identifiers are unchanged and simulated user rows are intact.

### 8.10 Final catalogue and PostgreSQL (steps 11 to 13)

- The final catalogue covers the 220 composers and the 25,195 entries. Works of the 165 other composers are complete at the `source_only` level. The application must work with incomplete metadata, so every enriched field is nullable.
- Schema in plain PostgreSQL SQL, compatible with a later move to Supabase. Follow the tables Elie envisaged in his draft (composers, works, work sources and external identifiers, instruments, movements) and add catalogue references, merge redirects, provenance and enrichment state. User tables belong to the next stage; anticipate their foreign keys and the unique `(user_id, work_id)` constraint, and create them only inside the load test.
- Import files plus an idempotent loader.
- Real load test on a local PostgreSQL. Check what the Mac already has; ask before installing anything (gate G2). Verify counts, foreign keys, uniqueness, an idempotent second load, the incremental scenario of 8.9, and the product draft's sample searches ("mozart k466", "dvorak", "elgar violoncelle").

### 8.11 Final report (step 14)

Coverage per field by epoch and by composer, separately for the 55 and the 165; matches per tier; measured precision with intervals; conflicts between sources; duplicates decided and left open; unresolved lists; known limitations; the commands that reproduce everything.

## 9. Gates

Stop and ask Elie, in French and briefly, only here:

- **G0, at the start.** If `PHONY_CONTACT` is not set, ask for the contact (email or URL) used in the User-Agent. Earlier scripts took it from `--contact` or that variable; it is stored nowhere in the repository. Report the network test result.
- **G1, before the bulk download.** After steps 1 to 8: present the v1 to v2 comparison, the pilot results on six composers, the strategy comparison, the exact request volume, and the ensemble-convention question. Wait for his go.
- **G2, system software.** Before installing PostgreSQL, Docker, uv or anything else system-wide.
- **G3, musical judgement.** Ambiguous matches or duplicates that need a musician's decision, batched.
- **G4, the end.** Deliver the final report. Do not start the frontend without his go.

## 10. First actions

1. Read `docs/product-spec.draft.md`.
2. Inspect the environment: Python versions, uv, git, Docker, psql, `PHONY_CONTACT`.
3. Test the network with a single sizing request for Arvo Pärt (artist `ae0b2424-d4c5-4c54-82ac-fe3be5453270`, `limit=1`) and a proper User-Agent.
4. Start roadmap step 1, then continue in order.

## 11. Out of scope

Frontend, Supabase or any cloud resource, durations, premiere dates, recordings, deep enrichment of the 165 other composers, bulk portrait downloads, MusicBrainz tags, genres, ratings and annotations.
