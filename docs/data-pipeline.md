# Phony — Data pipeline

This document is the reference for the data milestone: sources, stages, data model, decisions and commands. Since 2026-12-16 the app is a native iOS app (`product.md`); the overview of the whole project is `history.md`. It replaces the handoff of 2026-12-12 (kept in git history, commit `29f1f20`). Figures marked *measured* were computed on the real files; *estimate* marks projections.

## 1. Mission and principles

Finish the data engineering of Phony V1 before any app work: roadmap steps 1 to 14 (section 9). Done on 2026-12-16; the next pipeline step is the SQLite catalogue for the iOS app (6.10). Missing metadata is acceptable. Wrong or invented metadata is not.

- Rich data, simple interface. Robust and maintainable without over-engineering. Data reliability beats speed and coverage.
- Unknown stays `null`. Every value traces to a source record; nothing is filled from general knowledge of the repertoire.
- Source fields are never overwritten. When sources disagree, every observation is kept, a displayed value is chosen by documented precedence and the conflict is flagged.
- Human decisions are versioned in git (`config/`, `decisions/`); machine outputs are reproducible and ignored (`data/`).

## 2. Sources and licences

| Source | Use | Licence notes |
| --- | --- | --- |
| Open Opus | Catalogue: 220 composers, 25,195 work entries | Data in the public domain (CC0 1.0): "API: GPL v3.0, Data: Public Domain" in the official README (github.com/openopus-org/openopus_api) and "All Open Opus data is in the public domain" on openopus.org, checked on 2026-12-16. The API code (GPL-3.0) is not used. No licence is stated for the portraits: they are linked, never bundled |
| Wikipedia | Composer biographies | CC BY-SA 4.0; keep the revision link, attribution, licence link and modification notice |
| Wikidata | Composer identities, dates, MusicBrainz artist IDs, name variants for search | CC0; keep provenance |
| MusicBrainz | Work identities, hierarchy (movements), catalogue numbers, composition dates, keys | Core data CC0. Annotations, tags, genres and ratings are CC BY-NC-SA 3.0: never ingested |

## 3. Repository layout

| Path | Content | Versioned |
| --- | --- | --- |
| `scripts/*.py` | Legacy v1 scripts, frozen (reproducible baseline) | yes |
| `src/phony_data/` | Pipeline package, one CLI `phony-data` | yes |
| `tests/` | Tests; fixtures are small extracts of real files with real IDs | yes |
| `config/priority_composers.toml` | The 55 priority composers, by Open Opus ID | yes |
| `config/catalogue_systems.toml` | Catalogue-system registry | yes |
| `decisions/` | Gold labels, match reviews, duplicate decisions | yes |
| `data/raw/` | Source caches; append-only (new files may be added, existing ones are never edited or deleted) | no |
| `data/processed/`, `data/normalized/`, `data/enriched/`, `data/musicbrainz/pilot/` | v1 outputs, frozen | no |
| `data/build/` | All new derived outputs, partitioned per composer | no |

Caches live only on disk. A dated archive of `data/` outside the repository was planned before the bulk download and was not made; the raw cache is append-only, so an archive made now still holds every page.

## 4. Baseline audit (v1, measured)

### 4.1 Legacy scripts and files
- `fetch_openopus.py` downloads Open Opus into `data/raw/openopus_detailed/` (10 epoch files, 219 work files; Mozart, ID 196, comes from `data/raw/mozart_works.json`) and writes `data/processed/`.
- `normalize_catalog.py` (text rules v1) writes `data/normalized/` (`composers.json` 220, `works.json` 25,195 entries with unique string IDs and valid composer links, `normalization_report.json`, `duplicate_candidates.json`). It is deterministic: re-running it into another directory reproduces the four files byte for byte. This is the v1 regression check.
- `enrich_composers.py` and `repair_composers.py` produce `data/enriched/composers.json`: 220 of 220 composers matched (190 strict automatic matches, 30 reviewed Wikidata overrides), each with biography, Wikipedia attribution, Wikidata ID and MusicBrainz artist IDs. 13 birth or death year discrepancies between Open Opus and Wikidata are retained, not overwritten. `data/enriched/trial/` is not the full catalogue. `composer_repair_report.json` contains an absolute backup path with the user name: never version it.
- Four composers carry two MusicBrainz artist IDs: Dowland (102), Lassus (88), Borodin (43), Gounod (29). None is a priority composer; verify which ID is correct before browsing them.
- `fetch_musicbrainz.py` browsed works for Mozart, Elgar and Khachaturian into `data/raw/musicbrainz/pages/<artist_mbid>/<offset>.json` (70 pages, request `/ws/2/work?artist=<mbid>&limit=100&offset=N&fmt=json&inc=aliases+artist-rels+work-rels`). The fetch needed 109 HTTP requests for 70 pages (39 retries at a 1.15 s interval, cause not logged). `data/musicbrainz/pilot/catalogues/` holds redundant pretty-printed copies; they are not used.

### 4.2 Open Opus text rules v1
- Coverage over 25,195 entries: form 51.6%, instruments 28.3%, solo instruments 4.6%, key 24.8%, work number 7.2%, catalogue references 47.8%. `composition_year` and `duration_minutes` are null everywhere.
- Catalogue systems were scoped by composer short name: `H.` listed `Bach`, which is J.S. Bach, so C.P.E. Bach's 296 Helm numbers were lost; `Wq.`, `RV` and `BWV` applied to every composer (Strauss Jr's own `RV` numbers were read as Ryom numbers).
- About 3,300 catalogue-like tokens were left unparsed. Same letters denote different catalogues (`K.` is Köchel for Mozart, Kirkpatrick for D. Scarlatti and Kirchmeyer for Stravinsky; `L.` is Lesure for Debussy and Longo for Scarlatti). Case is meaningful (31 TWV numbers differ only by case, `55:A4` is not `55:a4`; Hoboken numbers such as `IV:Es1`).
- About 670 titles contain a tonic without a mode ("in D"); v1 extracted nothing.
- 3,400 source titles carry stray whitespace; `source_title` keeps the original.
- Instruments are only those written in the title: a string quartet yields nothing. "alto" (always a voice in this catalogue) was mapped to viola.
- Duplicate candidates: 204 groups with identical folded title (459 entries); 97 identical on title, subtitle and genre; 50 span two genres (possibly an opera and its suite). 349 groups share an identical reference list within one composer, often distinct pieces of one opus: a shared reference is not evidence of duplication.

### 4.3 MusicBrainz pilot (Mozart 196, Elgar 198, Khachaturian 218)
- 6,807 works cached (5,541, 801, 465). Parts with a parent: 3,901, 471, 285. Arrangements: 1,213, 238, 38. Top-level originals: 1,099, 200, 143.
- `parts` forward means the current work is the whole; backward means it is a part. `arrangement` and `orchestration` backward mean the current work derives from the target. Also present: `other version`, `revision of`, `based on`, `medley`, `musical quotation`.
- Artist relations: `composer` (its `begin`/`end` carry composition dates), `arranger`, `instrument arranger`, `orchestrator`, `reconstructed by`, `revised by`, `previous attribution`, `librettist`, `lyricist`, `translator`, `dedication`, `commissioned`, `premiere`.
- `parts` attributes over 9,404 relation entries: none 5,517, `movement` 3,049, `number` 690, `part of collection` 78, `act` 70. `ordering-key` and title structure are needed.
- Hierarchy depth reaches 3. Mozart has 17 multi-parent works and 29 parents outside his browse result.
- `type` is set on 14% of works; a `Key` attribute on 1,070. No durations, no structured instrumentation. Composition dates on top-level originals: 409 of 1,099, 116 of 200, 122 of 143.
- Noise exists: pop songs crediting Mozart, "catch-all for arrangements" entries, cadenzas by other composers.
- The pages were fetched without `series-rels` and `url-rels`.

### 4.4 Matching baseline
Exact folded title or alias: 125 unique, 32 ambiguous, 628 unmatched out of 785 pilot entries; only 49 unique matches have movements; at least 4 of the 125 point at arrangements. A throwaway prototype matching on catalogue numbers first reached 549 unique (unvalidated).

### 4.5 Hard cases kept as regression fixtures
Double Köchel numbering (`K.80` against `K. 73f/80`); completions (`K.386`); a number only in a movement title (`K.161` against `K. 141a`); arrangement twins (`K.388`); sloppy number parsing (`K.27` must not hit `K. Anh. H 12,12 / 626b`, `K.42` must not hit `K. 42 (Fr 1771a)`); orphan movements with Italian titles; translated titles (`K.384`); an Open Opus entry that is itself an arrangement (`K.107 no. 2`); items of a collection (Elgar op. 2 no. 1, op. 27a/27b); shared opus with different entities (Elgar op. 12, op. 11); sources disagreeing on key (Khachaturian Symphony no. 2; Trio op. 30); versions (Gayane op. 50 and op. 89); loose titles (Masquerade, The Battle of Stalingrad op. 74/74a, Sonata-Song op. 107).

## 5. Scope decisions (Elie, 2026-12-12)
- Keep all 220 composers, all 25,195 entries, composer biographies and metadata, and every product feature for every composer.
- Normalization v2 applies to all entries (local processing, no requests).
- Deep enrichment through MusicBrainz is limited to the 55 priority composers (`config/priority_composers.toml`; 10,700 entries, 42.5%). The 165 others follow later, one composer at a time.
- The pilot is extended with J.S. Bach (87), Schubert (183) and Pärt (5). No Renaissance pilot.
- Durations and premiere dates are postponed. No per-recording requests.
- Precision target: at least 98% for automatically accepted matches, measured on an independent representative sample. Lower reliable coverage beats high coverage with errors.
- Duplicates are merged non-destructively. The pipeline is incremental (hard requirement).
- Metadata priorities: (1) reliable identification, (2) form, (3) instruments and solo instruments, (4) movements, identified and ordered, (5) catalogue references and opus, (6) year or period of composition, (7) key, (8) other.

Near-homonyms not selected: C.P.E. Bach (192), J.C. Bach (109), Alessandro Scarlatti (65), Johann Strauss Jr (165), Webern (6). Fourteen priority composers have no parsed reference (Bruckner and Wagner gained some in v2); for them matching rests on titles.

## 5b. Lighter V1 (Elie, 2026-12-15, answers at G1)
The data milestone is cut down to reach the application quickly. This section overrides older plans where they differ.
1. **Matcher frozen.** Matcher 1.1 is tagged `matcher-1.1` and no longer changes, except for a real bug (crash or massive systematic error), followed by a new check.
2. **Download.** The 49 remaining priority composers are downloaded with `aliases artist-rels work-rels series-rels url-rels`.
3. **Export contract for the app** (section 6.8): composers, works split by composer, a search index, a redirect table for merged duplicates. A work's permanent identifier is its Open Opus ID. Every enriched field is nullable from the start (movements, composition, form, key, instruments, alternative titles). The export folder is generated and ignored by git.
4. **Link acceptance.** Only tier 1 (catalogue reference) without a review flag is linked. Other tiers are not linked; there is no review queue, but their candidates are kept in a file for later. Quick check: 100 random tier-1 links among the 49, verified on the MusicBrainz records; at most 2 errors means accepted. Otherwise restrict to numbers confirmed by a MusicBrainz series and check again; if that fails too, stop and ask Elie. No statistical bound. Outcome (6.9): 3 errors at first, 1 after the series restriction, which was the rule until the policy below.
11. **Acceptance widened (Elie, 2026-12-15).** Every clean tier-1 match is linked, with or without a confirming series; Elie accepts the risk. Each link carries `link_basis`: `series_confirmed`, `catalogue_only` or `manual_review` (an override checked by hand). Exception: Respighi, whose tier-1 matches without a series are linked only after a check one by one. Informative check of 50 `catalogue_only` links (stop only above 5 errors), and a manual review of every kept candidate of Mahler, Ravel, Franck and Stravinsky, linked through `[[link]]` overrides (6.9).
5. **Enrichment of linked works only:** ordered movements; composition date or period; MusicBrainz work type for the form; key (if sources contradict, the Open Opus title wins and the conflict is recorded; changed from an empty field by Elie after the V1 report); instruments from titles and the ensemble convention (validated as it is); MusicBrainz alternative titles for search; structured catalogue numbers from series; IMSLP and Wikidata links stored but not used. Nothing else, no additional source.
6. **BWV 668 / 668a** are not linked (Open Opus swaps their numbers).
7. **Duplicates.** Merge only groups with a distinctive title (catalogue number or proper name), identical on title, subtitle and genre, without contrary evidence. Generic titles ("Toccata for keyboard") are excluded. A merge is a reversible redirect; nothing is deleted.
8. **Overrides.** `decisions/overrides.toml`, versioned and applied as the last step: link, unlink, merge, unmerge, set a field with its source.
9. **Dropped for V1:** formal precision measurement, new rules, Wikidata instrumentation, PostgreSQL (moved to the Supabase step, then dropped on 2026-12-16 with the move to a native iOS app), detailed report.
10. **Then:** classification and matching of the 49, the check of item 4, enrichment, a new export, and a short report in a README section, since moved to `docs/data-report.md` (counts, coverage per field for the 55 and the 165, check result, known limits, commands). Stop there; the frontend starts in a new session.
11. **After the V1 report (Elie, 2026-12-15):** single-letter catalogues read without a dot and numbers compared without leading zeros (6.9); a `nationality` per composer from `decisions/composer_nationalities.toml`, disputable cases decided by Elie with the rule of 6.8; the title key wins conflicts. Composer instruments and birthplaces are not exported.

## 6. Stages

### 6.1 Normalization v2 (`phony-data normalize`, implemented)
Input `data/processed/`. Output `data/build/normalized/composers/<composer_id>.json`, one partition per composer with the composer record, the normalized works and the `inputs_digest`. A partition is rewritten only when its inputs change: the source records, the rules version, the source code of the rule modules, or the registry systems that apply to that composer.

Per work: verbatim source fields (`source_title`, `subtitle`, `searchterms`, `genre`, `popular`, `recommended`), and text-derived fields stamped with `rules_version`:
- `catalogue_references`: `system` (registry key), `label`, `number` (verbatim, case preserved, whitespace normalised), `sub_number` (within an opus or catalogue number), `alternates` (Köchel double numbering), `raw`, `verified`.
- `key`: `tonic` (MusicBrainz style: `C`, `B-flat`, `F-sharp`), `mode` (`major`, `minor` or null), `raw`. English, French, Italian and German phrasing. A tonic without a mode keeps a null mode. Titles with several keys or alternative keys ("in E or Eb") get no key and a `key_rejected` reason.
- `form`: a lexicon of forms; a descriptor after a comma ("…, song for voice") wins over earlier words; otherwise the earliest form word in the title, then the subtitle.
- `instruments`: names written in the title, provenance `openopus_text_rule_v2`; plus, for a whitelist of ensembles (string quartet, string trio, piano trio, piano quartet, piano quintet) named without explicit scoring, the conventional instruments with provenance `ensemble_convention` (string trio excluded before the Romantic epochs, where string trios were often for two violins and cello). Proposal subject to Elie's veto at G1.
- `solo_instruments`: only for works with a concertant word (concerto, concertino, concerto grosso, sinfonia concertante).
- `work_number`: the number after a form word ("Symphony no. 4"), never an opus sub-number.
- `search_text`: folded composer names, title, subtitle, search terms, form, key, instruments with French aliases, references in spaced and compact form (`k466`).

`phony-data compare-normalization` writes `data/build/reports/normalization_comparison.{json,md}`: coverage per field for all entries, the 55, the 165 and each epoch, with samples of changed values.

### 6.2 Catalogue-system registry
`config/catalogue_systems.toml`. Each system has a stable key, a display label, the composers it applies to (`*` for opus, WoO and a bare `Anh.`), literal prefixes, a number grammar (`plain`, `opus`, `appendix`, `lettered`, `slash_pair`, `colon_group`, `roman_slash`, `hoboken`, `twv`, `kochel`), and `verified` with a source. Single-letter prefixes require a dot unless the system is marked `dotless` (Liszt's `S225/R45`; since 2026-12-15 also Kirkpatrick, Longo, Köchel, Deutsch, Burghauser, Ratner, Holoman, Jähns, Lesure, Holst and Pedarra, because MusicBrainz writes `K 428`, `D 882`, `P 141`). Numbers are compared without leading zeros in each digit run (`P. 016` equals `P.16`); the stored number and the displayed text keep the source form. A system is named only when a reliable source confirms what the prefix designates for that composer (Wikipedia's list of catalogues at a fixed revision, or a cited page); otherwise its key starts with `unverified_` and keeps the raw prefix as label. Identity is composer-scoped: two composers never share a system unless it is the same catalogue (BWV covers J.S. Bach and the BWV Anhang works attributed to C.P.E. Bach).

Numbers are compared through a canonical form that removes whitespace and non-decimal dots, keeps case (except for opus and Köchel letters), strips `posth.` from opus numbers and adds the colon in Hoboken numbers (`XI107` = `XI:107`). A Köchel reference contributes its main number and its alternates; a one-digit item after another (`439b/2`) is a sub-number, not an alternate; `deest` is never an identifier.

### 6.3 MusicBrainz classification (`phony-data classify`, implemented)
Input: the cached browse pages of one artist (`data/raw/musicbrainz/works/<includes>/<artist>/` when present, else the legacy `data/raw/musicbrainz/pages/<artist>/`). The cache must be complete: one `work-count`, every offset from 0 in steps of 100, and as many distinct works as the count; otherwise the composer is reported `incomplete_cache` and nothing is written. Output `data/build/musicbrainz/classified/<composer_id>.json`, skipped when the pages, the classifier code, the classifier version and the composer's registry systems are unchanged.

Each work gets one class, decided in this order, with the evidence that decided it:
1. When the artist is not credited as composer: `noise` for a `previous attribution` only or no role, `arrangement` with `other_hand` false when the artist is credited as arranger (the composer's own arrangement of someone else's music, such as Mozart's K. 107 after J. C. Bach).
2. `noise` for "catch-all" entities; for top-level works with another composer credited, no catalogue reference and no completion note (film and pop pieces crediting the composer); for titles without Latin letters and without a reference.
3. `arrangement`: `arrangement` or `orchestration` towards another work of the same catalogue, an arranger or orchestrator credit, or an arrangement note in the disambiguation. `other_hand` is true when an arranger other than the composer is credited, null when nobody is credited.
4. `version`: `revision of` or `other version` towards another work of the catalogue, `reconstructed by` or `revised by` another artist, or a completion note ("completion", "compl.", "reconstr", "edition" in the disambiguation or in a parenthesis of the title; "completed/elaborated/reconstructed/realised by" anywhere in the title). `other_hand` is true when another person intervened (including a co-composer).
5. `part` when the work has a parent. The part type comes from the parent relation attribute (`part of collection` gives `collection_item`; `movement`, `act`, `number`), otherwise from the title structure after the colon (`No. 5`, `III.`, `Act II`, `Scene`, `Part`), otherwise `unknown`. A work without parent and without children whose title has a part structure is an orphan part.
6. `collection` when at least half of its children are `part of collection`; otherwise `work`.

A co-composer alone does not make a version: theme authors of variations (K. 24 on Graaf, K. 25 on a traditional melody), collaborative works (Symphony no. 37 K. 444 with Michael Haydn) and canonical entities completed without a note (K. 402 by Stadler) stay works; `co_composers` lists the names.

Some derivation links are not evidence, because MusicBrainz records them in the wrong direction or towards material by others:
- links to a catch-all entity (the canonical *Entführung* K. 384 is recorded as an arrangement of its own catch-all);
- links to a work that itself carries an arranger credit or an arrangement note, when the current work carries neither (the canonical Serenade K. 388 is recorded as an arrangement of Mozart's own wind-quintet version);
- `arrangement`, `orchestration` and version links to works outside the composer's catalogue, when the composer is credited and no arranger is (K. 265 is recorded as an arrangement of the French tune "Ah, vous dirai-je, Maman").

Catalogue references come from the title with parenthesised text removed, then from the full title, then from the disambiguation ("K. 34" for *Scande coeli limina*), then from the aliases (`reference_source` says which). Aliases carry performance notes ("cadenza: Beethoven, WoO 58") and parentheses refer to other works ("Cadenza … (K. 488), K. 626a/I"). Köchel items may be joined by `/` or `+` (`K. 208+102`); opus and Köchel letters compare without case (`op. 82A` = `op. 82a`), other systems keep case. Also kept per work: MusicBrainz `type`, `Key` attribute split like Open Opus keys, composition dates from the composer relation, `fragment` and `doubtful_attribution` flags from the disambiguation, parents (with `in_catalogue`), children ordered by `ordering-key`, other work relations, aliases with locale. Ancestry is followed to depth 3; a part inherits `ancestor_arrangement` (unless the arrangement is the composer's own), `ancestor_noise` or `ancestor_version_by_other_hand` from any ancestor.

Pilot results (classifier 1.1): Mozart 840 works, 2,973 parts, 3 collections, 870 arrangements, 405 versions, 450 noise; Elgar 172, 362, 3, 214, 9, 41; Khachaturian 138, 275, 1, 31, 4, 16.

### 6.4 Matching v2 (`phony-data match`, implemented)
This section describes matcher 1.0 as frozen at git tag `matcher-frozen-pilot`; 6.6 lists what matcher 1.1 changed (main entity instead of the version chain, scoring rule, grouped entries, authoritative references, removed rules).

Inputs: the normalized partition and the classified MusicBrainz works of one composer. Output `data/build/musicbrainz/matched/<composer_id>.json`, skipped when both inputs and the matcher code are unchanged. `phony-data report-matching` writes `data/build/reports/matching.{json,md}`: per-composer counts, tiers, the comparison with the v1 baseline and the review list.

Candidates are the composer's own classified works. Each tier builds a pool; vetoes remove candidates; filters and tie-breaks narrow the rest; the first tier that leaves an answer decides.
1. `catalogue_reference`: same composer-scoped system, intersecting identifiers (number and alternates), same sub-number.
2. `number_within_catalogue`: the entry has a sub-number ("op. 10 no. 3"); candidates are children of a work carrying the bare number, numbered in their title ("No. 3") or by `ordering-key` within a collection.
3. `form_ordinal_scoring`: same form and ordinal ("Symphony no. 3"), instruments equal or unknown on one side.
4. `form_key_scoring`: same form, same key with mode, same written instruments, and a single survivor. The key only counts together with form and scoring.
5. `title_similarity`: title and alias variants (catalogue numbers removed; scoring clauses such as ", for small orchestra" removed; the part before the first comma when the rest is only a descriptor, never "suite from", "after", "on", "arranged"); at least 0.92 and 0.1 ahead of the runner-up.

Vetoes: not credited as composer (except the composer's own arrangement found by its own number in tiers 1–2: Mozart's pasticcio concertos K. 37–41 and K. 107, credited to him as arranger); noise; arrangements and versions by another hand, and anything below them, unless the Open Opus entry says it is an arrangement or completion; parts other than collection items for a whole entry (an entry with a sub-number may take numbered or unknown parts, an excerpt any part); conflicting numbers in a shared system or sub-numbers; from tier 3 on, conflicting ordinals or forms.

Filters and tie-breaks, in order: keep the enclosing work over its parts; keep the original over versions of it (version chain); prefer works over own-hand versions over own arrangements; when some candidate has the entry's form or instruments, drop those with a different one; key (one agrees, all others conflict); a title that merely extends another candidate's title, or carries a part suffix after a colon, gives way (tiers 1–2); title similarity at least 0.5 and 0.2 ahead; MusicBrainz duplicates (names at least 0.9 alike, tiers 1–2 only) resolve to the entity with most structure (children and incoming links, then key and dates, then aliases). Otherwise the entry is `ambiguous` with its candidates.

A chosen candidate is withheld when signals contradict it: conflicting ordinal or instruments (keyboard instruments count as one family) leave the entry `ambiguous`; in tiers 1–2, a different form or instrumentation without key or scoring support and with under half of the entry's title words in the candidate's names makes it `unmatched` with `title_mismatch` (Open Opus "Komm, liebe Zither, K.367" would otherwise land on the Idomeneo ballet music). In tiers 3–5 a key conflict also leaves the entry ambiguous. When nothing is chosen, three cases stay visible as `ambiguous`: `reference_in_part_only` (the number exists only on a movement or number of another work: K. 161 inside Symphony no. 50 K. 141a, K. 584 inside Così), `only_other_hand_candidates` (only completions or arrangements by others exist: Erik Smith completions, Süßmayr's K. 412/514), `part_only_candidates`.

Flags on matched entries put them on the review list: `duplicate_landing` (two Open Opus entries on one MusicBrainz work, often Open Opus duplicates such as K. 136 and K. 138), `key_conflict`, `form_differs`, `instrument_conflict`, `reference_unconfirmed` (title match while the entry carries a number the candidate lacks), `version_choice` (the original was kept over a richer own-hand revision, as for K. 550 without and with clarinets).

Pilot result (785 entries, Mozart, Elgar, Khachaturian): 672 matched, 32 ambiguous, 81 unmatched, against 125, 32 and 628 for the v1 exact-title baseline. Of the 125 baseline matches, 115 land on the same work; the 10 others are a catch-all the baseline picked (K. 511), MusicBrainz duplicates resolved differently, K. 584 withheld, K. 550 (version chain) and the Reed completion of Elgar's Étude-Caprice withheld. Precision is not measured yet (step 6).

### 6.5 Pilot extension and precision measurement (steps 5 and 6)
Decisions recorded as they were taken (Elie's rules of 2026-12-13):
- **Freeze before new data.** Matcher 1.0 and classifier 1.1, with all rules and thresholds of 6.3 and 6.4, are frozen at git tag `matcher-frozen-pilot` (commit 2e314b0) before Bach (87), Schubert (183) and Pärt (5) are downloaded. They are matched with the frozen code and measured before any change. Any later change is measured again on a sample that did not serve for tuning (the 49 other priority composers).
- **Retrieval.** `phony-data size` (one `limit=1` request) then `phony-data fetch` (browse by artist, 100 per page, includes `aliases artist-rels work-rels`). Sizes: Pärt 345 works (4 pages), Schubert 2 852 (29), Bach 8 438 (85). MusicBrainz answered about one request in four with 503; the client's backoff absorbed them.
- **What counts.** Precision is decided on Bach, Schubert and Pärt only (never used for tuning before measurement). Mozart, Elgar and Khachaturian served to build the rules; their figures are reported separately and are indicative only.
- **Small tiers.** A tier with fewer than 150 matched entries on the three held-out composers is labelled in full; its bound is reported and the tier is marked "not certifiable before the validation on the 49".
- **Sample.** `phony-data precision-sample` draws matched entries stratified by tier with a fixed seed: a minimum per tier, the rest proportional. Output `data/build/precision/<name>/sample.json` (with the matcher's answer) and `packets.json` (without it).
- **Packets.** For each sampled entry: the Open Opus title and subtitle, and up to 12 MusicBrainz candidates of the composer, shuffled: every work sharing a catalogue reference (up to 8), then the closest titles; the matcher's choice is always present, so its presence says nothing. Each candidate shows its title, disambiguation, five aliases, parents (selectable), number of children, relations in plain words ("arrangement of: …"), co-composers and whether the composer is credited as composer.
- **Labelling.** A separate agent pass that never sees the matcher's answer labels each packet with the right MusicBrainz work, `none` (always offered) or `unsure`, and the evidence (catalogue number, key, title; an external source such as the MusicBrainz page, IMSLP or Wikipedia when the packet is not enough). Target definition, also used for the matcher afterwards: the work at the entry's granularity (whole work, number or movement); a generic Open Opus entry denotes the main MusicBrainz entity, not a particular version, revision or arrangement, unless its title names that version. Disagreements between the labeller and the matcher are settled on sources (MusicBrainz page, published work lists, IMSLP, Wikipedia), with the evidence recorded; only true musical dilemmas go to Elie at G3. Gold labels are versioned in `decisions/precision/<name>.json`; `phony-data precision-score` writes `data/build/reports/precision_<name>.json` with errors and the one-sided 95% exact binomial upper bound per tier.

Held-out run with the frozen code (diff against the tag empty for matcher, classifier and rules): Pärt 87 matched / 5 ambiguous / 14 unmatched, Schubert 822 / 9 / 31, Bach 848 / 84 / 49. Matched by tier on the three: catalogue_reference 1 660, title_similarity 87, form_key_scoring 6, form_ordinal_scoring 3, number_within_catalogue 1.

Samples drawn (seed 20261213): `heldout1`, 337 entries: 240 of the 1 660 tier-1 matches (one error allowed within the 2% bound) and every match of the other tiers (87, 6, 3, 1), which are therefore "not certifiable before the validation on the 49". `pilot1`, 60 entries from Mozart, Elgar and Khachaturian (at least 10 per tier), indicative only. Eight independent labelling agents, about 50 packets each.

**Precision of the frozen matcher (2026-12-13).** Gold labels: `decisions/precision/heldout1.json` (337) and `pilot1.json` (60). All 29 disagreements were settled in favour of the labeller after checking the MusicBrainz records; two `unsure` labels were adjudicated to `none` (Summa for violin, 2 violas and cello: no such entity; Bach "Sonata in G minor" without number or scoring: not identifiable).

| Tier | Held-out errors / labelled | 95% upper bound | Status |
|---|---|---|---|
| catalogue_reference | 5 / 240 (of 1 660) | 4.3% | fails |
| title_similarity | 16 / 87 (all) | 26.6% | fails; not certifiable before the 49 |
| form_key_scoring | 5 / 6 (all) | 99% | fails; not certifiable before the 49 |
| form_ordinal_scoring | 3 / 3 (all) | 100% | fails; not certifiable before the 49 |
| number_within_catalogue | 0 / 1 (all) | 95% | not certifiable before the 49 |

Pilot composers (used for tuning, indicative): 0 errors in 60, which shows how much the rules were fitted to them. Error families on the held-out set:
1. Versions named by scoring (15, Pärt): Open Opus lists versions such as "Fratres, for cello and piano"; the matcher strips the scoring clause and lands on the main entity, against the version rule. One Schubert entry ("Die Nacht, D. 983c") missed MusicBrainz "D. 983C" because Deutsch numbers keep their case, and landed by title on another "Die Nacht".
2. Catalogue reference found only on a part (5, Bach): "Prélude no. 9 en Mi majeur, BWV 878" names a movement of a Prelude and Fugue; tier 1 vetoes the part, then tiers 3 and 4 match a different work without any number ("Preludio E-Dur").
3. Open Opus entries grouping several works (3, Bach): "BWV 604; 697; 722" lands on the first work.
4. Main entity versus version (2, Bach): BWV 1080 landed on the 1742 autograph (BWV 1080.1) instead of the main "Die Kunst der Fuge"; BWV 732 landed on BWV 732.1 (formerly 732a) instead of 732.2 (formerly 732).
5. Under-specified entries matched on form and key (3, Bach): "Sonata in G minor", "Prelude in C major, BWV deest" (landed on BWV 870a), and a single Adagio landing on the whole oboe concerto BWV 1059R.

**Throttling (2026-12-13).** In the first download 91 of 212 requests (43%) got 503, 38 to 48% per one-minute window at 1.2 s spacing. Every 503 whose body was logged reads "The MusicBrainz web server is currently busy", the overload answer, not the rate-limit answer. Widening the interval did not help: at 6 s the rate rose to 78%. Changes: the interval counts from the end of the previous request; each 429/503 widens it by 0.5 s up to 6 s for the rest of the run; the backoff is exponential from 2 s with `Retry-After` as a floor, capped at 120 s, over 8 attempts; the log records the answer's text and the interval; `phony-data request-stats` reports the throttled rate per window.

### 6.6 Matcher 1.1 (decisions after the held-out measurement, 2026-12-13)
These changes were tuned on the held-out set, which therefore no longer certifies anything; every tier is measured again on a sample of the 49 other priority composers; under 5b this became the check of 6.9.
- **Version rule (Elie, rule 3).** Works linked by revision, other-version, arrangement or orchestration form a lineage. A generic Open Opus entry takes the lineage's main entity: the member with most structure (children plus incoming links), then the original, then a work over a version; an arrangement is never the main entity. This replaces the "keep the original" filter and the `version_choice` flag. Applied: K. 550 now lands on 724cdab2 (2nd version, with clarinets, the entity carrying the arrangements) instead of the first version; BWV 1080 on "Die Kunst der Fuge" (e562bb8c) instead of the 1742 autograph; K. 80, K. 345, BWV 4, 21, 58, 66, 245 and 815 likewise on their main entity. A version entity is not penalised as a class once it is the main entity.
- **Version named by scoring.** An Open Opus scoring clause (", for cello and piano") is reduced to its words (singular, "chorus" = "choir", without "and/for/or/the/with"); a candidate's scoring comes from a disambiguation starting with "for", else from its title. Exactly one equal candidate: it is chosen (Fratres for violin and piano, for string quartet, for violin, string orchestra and percussion; Psalom for string orchestra; Stabat Mater for choir and string orchestra). None equal while some candidate states a scoring: `version_unresolved`, ambiguous (Fratres for cello and piano or for strings and percussion, Summa for strings, the trombone version of An den Wassern zu Babel, which MusicBrainz lacks). This withholds a few entries a reader would call generic (Mozart K. 375 "Serenade for Winds", sextet and octet versions; Elgar op. 34, op. 43, op. 11): a missing link is preferred to a doubtful one.
- **Bach renumbering.** A MusicBrainz disambiguation "former BWV X" replaces the decimal BWV³ number by X for matching ("BWV 732.1, former BWV 732a" answers to BWV 732a; BWV 732.2 to BWV 732). "Formerly attributed to …" is ignored.
- **Grouped entries.** An Open Opus entry naming several works of the same catalogue ("BWV 604; 697; 722", "D. 600; D. 610") stays unlinked (`grouped_entry`) when the chosen work lacks one of the numbers and MusicBrainz holds that number on an unrelated work. Numbers MusicBrainz does not know do not count (D. 2e and D. 993 name one fantasia).
- **References are authoritative.** When the entry's catalogue reference is carried by one of the composer's own MusicBrainz works or parts, form, scoring and title tiers (3 to 5) are not tried: "Prélude no. 9 en Mi majeur, BWV 878" stays `reference_in_part_only` instead of landing on an unnumbered "Preludio E-Dur".
- **Removed (rule 4).** `instrument_filter` (made redundant by the scoring rule, 0 uses), the `instrument_conflict` review flag (unreachable: the conflict always withholds) and the `reference_elsewhere` flag (unreachable). Kept although rare: tier 2 `number_within_catalogue` (1 use; needed where collection items carry no opus number, as in many Chopin or Beethoven sets), `sub_number_conflict` (6 uses in tiers 1 to 4, counted by instrumentation), the tier-5 `ordinal_conflict` and `form_conflict` vetoes (4 and 57 uses, invisible in the output because tier-5 rejections are not stored), `tailed_titles_dropped` (0 uses; for orphan movements, frequent in Handel and Vivaldi).
- **Known limits.** Versions named without "for" ("L'Abbé Agathon, soloists, chorus and orchestra") still land on the main entity. Deutsch numbers keep their case, so Open Opus "D. 983c" misses MusicBrainz "D. 983C" and lands by title with `reference_unconfirmed` (review). Entries without number matched on form and key alone (Bach "Sonata in G minor") are wrong more often than right; see the acceptance policy.
- **Open Opus inconsistencies.** "Vor deinen Thron tret ich hiermit, BWV 668a" and "Wenn wir in höchsten Nöten sein, BWV 668" carry swapped numbers; the matcher follows the numbers. Listed for G3.

Effect on the gold sets (tuning data now, indicative): held-out 29 errors → 5 wrong, 17 withheld, 7 corrected, 4 correct answers withheld; pilot 60/60 unchanged. Remaining held-out errors: L'Abbé Agathon (tier 5, clean), Die Nacht (tier 5, review), three Bach tier-4 entries (two clean, one review).

**Provisional acceptance policy (until the validation on the 49).** A link is automatic when the entry is matched, carries no review flag, and comes from tier 1, 2 or 5. Tiers 3 and 4 always go to review (8 of 9 wrong on the held-out set before the changes, 2 of 3 still wrong after). On the six composers: 2 734 entries, 2 284 automatic links, 268 entries to review, the rest unmatched.

Rule usage on the six composers (matcher 1.1, entries where the rule applied; vetoes counted from stored rejections, tiers 1 to 4):

| Group | Rule | Total | Mozart | Elgar | Khachaturian | Bach | Schubert | Pärt |
|---|---|---|---|---|---|---|---|---|
| tier | catalogue_reference | 2356 | 548 | 79 | 4 | 898 | 823 | 4 |
| tier | number_within_catalogue | 1 | 0 | 0 | 0 | 0 | 1 | 0 |
| tier | form_ordinal_scoring | 4 | 0 | 1 | 2 | 0 | 1 | 0 |
| tier | form_key_scoring | 19 | 0 | 0 | 8 | 9 | 2 | 0 |
| tier | title_similarity | 168 | 1 | 50 | 11 | 15 | 3 | 88 |
| veto | not_credited_as_composer | 44 | 7 | 1 | 0 | 35 | 1 | 0 |
| veto | noise | 511 | 118 | 9 | 0 | 352 | 32 | 0 |
| veto | ancestor_noise | 10 | 3 | 0 | 0 | 7 | 0 | 0 |
| veto | arrangement | 487 | 84 | 19 | 2 | 303 | 79 | 0 |
| veto | version_by_other_hand | 36 | 25 | 2 | 0 | 5 | 4 | 0 |
| veto | ancestor_arrangement | 15 | 2 | 2 | 0 | 9 | 2 | 0 |
| veto | ancestor_version_by_other_hand | 3 | 2 | 0 | 0 | 1 | 0 | 0 |
| veto | part_type | 779 | 355 | 35 | 8 | 242 | 136 | 3 |
| veto | reference_conflict | 13 | 1 | 0 | 0 | 8 | 4 | 0 |
| veto | sub_number_conflict | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| veto | ordinal_conflict | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| veto | form_conflict | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| exception | own_arrangement | 29 | 11 | 0 | 0 | 14 | 0 | 4 |
| filter | kept_enclosing | 46 | 17 | 2 | 1 | 20 | 6 | 0 |
| filter | main_entity | 64 | 15 | 8 | 0 | 31 | 4 | 6 |
| filter | version_by_scoring | 12 | 1 | 2 | 0 | 1 | 1 | 7 |
| filter | preferred_class | 22 | 5 | 1 | 0 | 11 | 4 | 1 |
| filter | form_filter | 16 | 10 | 0 | 0 | 3 | 3 | 0 |
| tie-break | key | 1 | 0 | 0 | 0 | 0 | 1 | 0 |
| tie-break | extended_titles_dropped | 151 | 7 | 0 | 0 | 144 | 0 | 0 |
| tie-break | untailed_title | 10 | 4 | 0 | 0 | 6 | 0 | 0 |
| tie-break | tailed_titles_dropped | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| tie-break | title_similarity | 25 | 6 | 1 | 1 | 17 | 0 | 0 |
| tie-break | musicbrainz_duplicates | 10 | 3 | 2 | 0 | 5 | 0 | 0 |
| withhold | title_mismatch | 4 | 1 | 1 | 2 | 0 | 0 | 0 |
| withhold | ordinal_conflict | 7 | 7 | 0 | 0 | 0 | 0 | 0 |
| withhold | instrument_conflict | 2 | 1 | 0 | 0 | 1 | 0 | 0 |
| withhold | key_conflict | 2 | 1 | 0 | 1 | 0 | 0 | 0 |
| withhold | several_candidates | 19 | 4 | 0 | 1 | 10 | 4 | 0 |
| withhold | insufficient_margin | 18 | 0 | 0 | 2 | 11 | 0 | 5 |
| withhold | version_unresolved | 18 | 1 | 4 | 0 | 0 | 0 | 13 |
| withhold | grouped_entry | 20 | 0 | 0 | 0 | 19 | 1 | 0 |
| fallback | reference_in_part_only | 60 | 3 | 0 | 0 | 54 | 3 | 0 |
| fallback | part_only_candidates | 4 | 0 | 0 | 0 | 3 | 1 | 0 |
| fallback | only_other_hand_candidates (tiers 1-4) | 18 | 8 | 0 | 0 | 10 | 0 | 0 |
| fallback | only_other_hand_candidates (tier 5) | 7 | 0 | 4 | 0 | 3 | 0 | 0 |
| review | duplicate_landing | 50 | 18 | 4 | 0 | 6 | 18 | 4 |
| review | form_differs | 41 | 12 | 1 | 0 | 24 | 4 | 0 |
| review | key_conflict | 4 | 2 | 1 | 0 | 0 | 1 | 0 |
| review | reference_unconfirmed | 4 | 1 | 1 | 0 | 0 | 2 | 0 |

### 6.7 Retrieval strategy and volume (steps 7 and 8)
- **Sizing** (`phony-data size --priority`): the 55 priority composers hold 80 019 MusicBrainz works in 827 pages of 100. Six are cached and complete (Mozart, Elgar, Khachaturian, Bach, Schubert, Pärt). The 49 others: **61 577 works, 639 page requests**. Largest: Handel 55 pages, Vivaldi 45, Haydn 40, Beethoven 31, Verdi 25.
- **Extra includes test** (one request, Bach page 0, `series-rels url-rels`): 37 of 100 works belong to a catalogue series carrying the number as a structured attribute (e.g. series "Bach-Werke-Verzeichnis", number "BWV Anh. 74"), an independent source of catalogue numbers; `url-rels` bring IMSLP (21), bach-digital work-list entries (7), Wikidata (4) and AllMusic links, useful for enrichment, not for matching. Same pages, so no extra request; only larger answers.
- **Strategies compared.**
  - API browse by artist, 100 per page (current code, resumable, per-composer manifests): 639 requests for the 49; at the observed 1.8 attempts per success about 1 150 HTTP calls, between about 15 minutes (quiet server) and 2 hours (busy server, spacing plus backoff).
  - JSON dumps (data.metabrainz.org, latest 2026-12-12): `work.tar.xz` is 661 MB compressed, one download, no rate limit, every work of every composer at one date; needs new streaming code, many GB once decompressed, and a check that its relationships match the API's.
  - Selective retrieval per Open Opus entry: one search per entry, several thousand requests and weaker evidence; rejected.
  - Cache reuse: the six cached composers are kept as they are.
  - Recommendation: API browse with `aliases artist-rels work-rels series-rels url-rels` for the 49 (no extra request), resumable, preferably at a quiet hour; JSON dumps as fallback if the busy rate stays near 50%, and for any later extension to the 165 other composers.
- **Spacing retained (rule 5).** Every logged 503 reads "server busy"; the throttled share did not fall with spacing (43% at 1.2 s from request start, 56% at 1.2 to 2.9 s, 48% at 3 to 4.9 s, 49% at 5 to 6 s over 320 requests), so it reflects MusicBrainz load, not our rate. Retained for the bulk download: start at 1.2 s between the end of one request and the next (MusicBrainz allows one per second), plus 0.5 s per 429/503 up to 2 s for the rest of the run (ceiling lowered from 6 s on 2026-12-15: during the download of the 49 the throttled share stayed at 25 to 62% per three-minute window at 5.2 to 6 s, so the wider spacing only slowed the run; 2 s keeps us under one request per second), exponential backoff 2 s to 120 s with `Retry-After` as a floor, 8 attempts, a failed composer skipped and resumed on the next run. `phony-data request-stats` gives the rate per window.

### 6.8 App export (`phony-data export`, contract `phony_export_1`)
Generated into `data/build/export/` (ignored by git, rebuilt in seconds). Compact UTF-8 JSON. The app reads only these files.

**Steps, in order.** (1) Links: a matched entry is linked if it comes from tier 1 (catalogue reference) with no review flag. `link_basis` is `series_confirmed` when one of its Open Opus catalogue numbers is confirmed by a MusicBrainz series on the target (same system, number and sub-number; see 6.9), else `catalogue_only`. Respighi (composer 173) is the exception: a clean tier-1 match without a series is not linked and is kept with `reason` `review_required`. Every other matched or ambiguous entry with candidates goes to `data/build/musicbrainz/unlinked_candidates.json`, unlinked, with `reason` `not_tier_1_clean`. (2) `[[unlink]]` and `[[link]]` overrides replace the computed decision; a `[[link]]` gives `link_basis` `manual_review`, and its entry leaves `unlinked_candidates.json`. (3) Enrichment (linked works only, plus the Open Opus fields every entry has). (4) Duplicate redirects, then `[[unmerge]]` and `[[merge]]` overrides. (5) `[[set]]` field overrides (`clear = true` sets null; a `composition` value may give only `begin` or only `end`, the other bound becomes null). (6) `[[conflict]]` overrides: a key disagreement that no MusicBrainz key attribute carries (a key in the MusicBrainz title, for instance) is added to `conflicts` with its source; the exported key is unchanged, and the work must have one. Overrides live in `decisions/overrides.toml` (versioned); an invalid override stops the export.

**Files.**
- `manifest.json`: `export_version`, `generated_at`, `overrides_digest`, `counts` (composers, entries, works, redirects, linked, unlinked_with_candidates), `sources` (licence notes), `files`.
- `composers.json`: list of 220 objects: `id` (Open Opus), `name`, `complete_name`, `birth_year`, `death_year` (Open Opus; when Open Opus has none, the Wikidata date of death if all its statements give one year, at least year precision; null for a living composer), `epoch`, `nationality` (one English demonym or null, from `decisions/composer_nationalities.toml`: the adjective of the first sentence of the Wikipedia biography, else the Wikidata description, checked against Wikidata citizenships; an entry with status `to_decide` is exported as null until Elie decides. Rule for disputable cases (Elie, 2026-12-15): the nationality of the country where the composer trained, usually the country of origin, or for one who arrived as a child the country where he grew up, unless a usage is massively established; one value only; the composers of the Franco-Flemish school are all `Franco-Flemish` and the English composers all `English`. All 220 are decided: 181 clear from the sources, 39 decided by Elie. Composer instruments and birthplaces are not exported), `portrait` (Open Opus URL, not downloaded), `priority` (one of the 55), `entries`, `works` (entries not redirected), `linked_works`, `biography` (`text`, `source_url`, `revision_url`, `attribution`, `license`, `license_url`, `modified`) or null, `wikidata_id`, `musicbrainz_artist_ids`.
- `works/<composer_id>.json`: `{composer_id, works: [...]}`, every Open Opus entry of the composer, redirected ones included.
- `search.json`: `{fields: ["id", "composer_id", "title", "text"], rows: [...]}`, one row per entry that is not redirected; `text` is folded (lower case, no accents or punctuation), tokens deduplicated: composer names, title, subtitle, search terms, form, key, catalogue numbers (Open Opus and series), MusicBrainz alternative titles, and the composer's name variants: Wikidata labels and aliases in English, French, German and Italian, plus the Russian ones transliterated (`ё` yo, `ж` zh, `х` kh, `ц` ts, `ч` ch, `ш` sh, `щ` shch, `ю` yu, `я` ya, `й` y, `ь` and `ъ` dropped, `е` ye at the start of a word, after a vowel or a sign, `-ий`/`-ый` at a word's end y: Чайковский gives chaykovsky). `phony-data fetch-names` caches them with 5 `wbgetentities` requests (50 IDs each, `props=labels|aliases`) in `data/raw/wikimedia_cache` (append-only, one file per request named by the SHA-256 of its URL); the export reads only that cache and stops if it is missing.
- `redirects.json`: `[{from, to, reason, source}]`; `source` is `duplicate_rule_v2` or `override`. A redirect never points at a redirected entry. Nothing is deleted: the redirected entry stays in its composer file with `redirect_to` set, and personal records on it can be moved by the app.
- `phony-data check-export` reads only the export and checks it against this contract: keys and types, null never written as an empty value, known sources and a source for every filled field, key values, links and `link_basis`, fields that only linked works carry, composition dates in ISO form and within the composer's life, each movement once, redirects (known works, same composer, no chain), no MusicBrainz work shared by two works not redirected, search rows (one per work not redirected, folded text containing the title), composer and manifest counts. Any error makes it fail. Notes do not: missing composer fields, movement positions null, repeated or with gaps (the app uses list order) and repeated movement titles.

**Work object.** The permanent identifier is the Open Opus ID (`id`, string). Always present: `id`, `composer_id`, `title`, `genre`, `popular`, `recommended`, `redirect_to` (null or the target ID), `sources`. Nullable, null meaning unknown (never an empty list): `subtitle`, `form`, `key` (`{tonic, mode}`, mode may be null), `instruments` (`[{name, source}]`), `solo_instruments` (names), `catalogue_references` (`[{system, label, number, sub_number, alternates, display, source}]`, `display` is the source text), `composition` (`{begin, end}`, ISO dates or years from the composer relation in MusicBrainz), `movements` (`[{position, title, kind, musicbrainz_id}]`; the app shows them in list order and never sorts or numbers them by `position`, which is the raw MusicBrainz ordering key, may be null and may skip numbers; the list is ordered by ordering key, then parts without one by natural title order, each part once even when MusicBrainz lists it twice; `title` drops a prefix before `: ` that every part of the work shares or that names the parent work (same words, or a close spelling without extra numbers), and keeps a prefix carrying the item's own number such as "Consolation in E major, S. 172 no. 1: Andante con moto"), `alternative_titles` (MusicBrainz title and aliases, for search; aliases may include recording-style names, so do not display them as canonical), `musicbrainz_id`, `link_basis` (`series_confirmed`, `catalogue_only` or `manual_review`; null when unlinked), `musicbrainz_type`, `links` (`{imslp: [...], wikidata: [...]}`, stored, not used by the app), `conflicts` (`[{field, values: [{value, source}]}]`).

**Field rules.** `form`: the Open Opus title rule, else the MusicBrainz work type. `key`: Open Opus title and MusicBrainz key attribute; if both exist and disagree on tonic or mode, the Open Opus title wins (Elie, 2026-12-15) and the disagreement goes to `conflicts`, a link to check later; if they agree, the one with a mode wins. `instruments`: Open Opus title rule and the ensemble convention (validated by Elie as it is at G1); for a linked work without them, instruments read from the MusicBrainz title. `catalogue_references`: Open Opus title references plus MusicBrainz series numbers parsed with the composer's catalogue systems (from the `series-rels` download; a bare number takes the system of its series through `config/musicbrainz_series.toml`, displayed as `<label> <number>`), deduplicated. Movements, composition, alternative titles, type and links exist only for linked works. `sources` names the origin of each filled field and of no null field: `openopus`, `openopus_text_rule_v2`, `ensemble_convention` (inside `instruments`), `musicbrainz_type`, `musicbrainz_key_attribute`, `musicbrainz_title_rule`, `musicbrainz_series`, `musicbrainz_composer_relation_dates`, `musicbrainz_parts`, `musicbrainz_title_and_aliases`, `musicbrainz_url_relations`, `musicbrainz_matcher_1.1_tier_1`, `override:<source>`.

**Duplicates (rule `duplicate_rule_v2`).** Entries of one composer with the same folded title and subtitle (case, accents and punctuation ignored, 2026-12-16) and the same genre are merged only when the title carries a catalogue number and no two of them are linked to different MusicBrainz works. The canonical entry is the linked one, then the recommended, then the popular, then the lowest ID. Proper-name titles were tried and dropped: identical names cover distinct settings too often (several Bach chorale preludes "Herr Jesu Christ, wah'r Mensch und Gott", Palestrina's masses, liturgical incipits), and title case defeats the detection. Such cases go through `[[merge]]` overrides. First export: 20 redirects. Version 2 adds 21 redirects that differed only by case, accents or punctuation (Vivaldi RV 553, Widor op. 34, Telemann TWV 55:C3, three J. C. Bach symphonies concertantes, Respighi P. 40, Byrd MB 84 and 85…); all 21 were read and are true duplicates.

**First export (2026-12-15, six composers linked):** 220 composers, 25 195 entries, 25 175 works after 20 redirects, 2 160 linked works, 410 unlinked entries with candidates kept; 20 MB in total (works 17 MB, search 2.9 MB, 0.7 MB gzipped).

### 6.9 Tier-1 check (point 4 of 5b, 2026-12-15)
Population: the clean tier-1 links of the 49 composers after matcher 1.1 (4 221). 100 drawn at random (seed 20261215) and checked one by one against the MusicBrainz records (title, disambiguation, key, catalogue numbers, version and arrangement relations), with the labelling criteria of 6.5: a generic Open Opus title goes to the main MusicBrainz entity, a title naming a version goes to that version, keys and scoring must agree.

- First check, all clean tier 1: **3 errors**, so refused. Tchaikovsky op. 19 no. 4 (Open Opus: the cello and orchestra version in D minor; link: the piano original in C-sharp minor); Bruckner Symphony no. 1, WAB 101 (generic entry; link: the "1877 Linz version, ed. Haas" edition while MusicBrainz has a "generic" entity); Sibelius Scout March op. 91b (generic entry; link: one of Sibelius's arrangements, for 2 female voices and piano, while the original is a part of "2 Marches, op. 91").
- Restriction: a link needs one of its Open Opus numbers carried by a MusicBrainz series on the target. 3 683 of the 4 221 (87%) qualify; none of the three errors does.
- Second check, 100 drawn from the 3 683 with the same seed: **1 error**, so accepted. Sibelius "3 Pieces, op. 96" is an orchestral entry in Open Opus while MusicBrainz has only the piano set; counted as an error to be safe. Doubtful but counted correct: Prokofiev "7 Songs, op. 89", linked to "7 Songs and a March, op. 89", the only op. 89 entity.
- The six pilot composers were first downloaded without `series-rels`; their rich pages were fetched after this check so that the same rule applies to them.
- **Scarlatti fix (2026-12-15).** Scarlatti had 0 links for 588 entries, 555 of them with a Kirkpatrick number. Cause: the registry required a dot after the single-letter prefixes `K` and `L`, MusicBrainz writes `K 428, L 131`, so 584 MusicBrainz titles carried no number and the entries fell to form and key, where several sonatas share a key. Not a matcher bug: Kirkpatrick and Longo are now `dotless` (normalization of the Open Opus titles is unchanged). Then a second cause: MusicBrainz series often give a bare number (`428`) and name the catalogue in the series name; such numbers were not read, which also removed every Wagner link. `config/musicbrainz_series.toml` maps a series to a registry system only when its name names that catalogue (Kirkpatrick, Longo, Köchelverzeichnis, Grieg EG, Wagner-Werk-Verzeichnis, Franck Werke Verzeichnis; "K Catalog" for Stravinsky was first left out, then mapped to Kirchmeyer, see below); the number is then read as `<label> <number>` in that system only. Result: Scarlatti 534 links; 30 drawn at random (seed 20261215) all correct (number, Longo number and key agree). Links added only through the table outside Scarlatti: Wagner 32 and Grieg 53, all checked, Mozart 77, 15 drawn and checked; no error.
- **Same cause, other composers (2026-12-15).** The other single-letter systems that MusicBrainz writes without a dot (Köchel, Deutsch, Burghauser, Ratner, Holoman, Jähns, Lesure, Holst, Pedarra) became `dotless`, and numbers are compared without leading zeros (Respighi's series write `P. 016`). Open Opus normalization is unchanged; no existing link changed. 19 new links (Respighi 16, Weber 2, Schubert 1), all checked: 2 errors, both Respighi, where Open Opus and MusicBrainz give the same Pedarra number to different works (P.90 '6 Liriche' against the String Quartet in D minor; P.89 'Melodie' against the single song 'In alto mare'). Both are unlinked in `decisions/overrides.toml` (Elie), so the 17 remaining links are all checked. Any future Respighi link must be checked by hand.
- **Acceptance widened (2026-12-15, 5b item 11).** The 563 clean tier-1 matches without a series became links with `link_basis` `catalogue_only`, except Respighi's 4, each checked by hand and linked by override. Informative check of 50 drawn at random (seed 20261215): **5 errors**, each a generic entry linked to one version: Sibelius Scout March op. 91b (an arrangement), Tchaikovsky Eugene Onegin (the German translation), Sibelius En saga (the "original 1892 version" instead of the unqualified work), Bruckner Symphony no. 9 (von Einem's Finale sketches), Beethoven "Waldstein" (the "initial, unpublished version"). All five are relinked by override to the main entity. Borderline, counted correct: Tchaikovsky Symphony no. 2 linked to its "original 1872 version", the root entity. Result: 554 `catalogue_only` links.
- **Stravinsky's "K Catalog"** (`40272ad6-3106-4e4d-9922-02796efab6bb`): its MusicBrainz annotation calls it the annotated catalogue of Stravinsky's works compiled by Helmut Kirchmeyer (Wikidata Q2365079), so it is mapped to `kirchmeyer`; a series number that already carries the letter (`K068`) is read without it. Open Opus titles carry no Kirchmeyer number, so the mapping adds catalogue references to linked works but no link.
- **Manual review (2026-12-15).** Every entry of Mahler, Ravel, Franck and Stravinsky kept in `unlinked_candidates.json` (204) was checked on its MusicBrainz record with the criteria of 6.5: the main entity for a generic entry (the original root when MusicBrainz hangs the revisions from it), the version the title or the Open Opus genre names (Keyboard against Orchestral, for instance), key and scoring consistent. A candidate outside the matcher's list was taken when it is clearly the work (Mahler Symphony no. 1, Ravel Violin Sonata no. 2). 184 links were added as `[[link]]` overrides with their reason (Mahler 17, Ravel 58, Franck 30, Stravinsky 79); 20 stay unlinked (`data-report.md`). When MusicBrainz marks a version standard or most common, that version is taken (Symphonies of Wind Instruments: the 1947 revision, corrected on 2026-12-16).
- **Full `catalogue_only` review (Elie, 2026-12-16).** The 509 `catalogue_only` links outside the sample of 50 were checked one by one on their MusicBrainz records, with the criteria of the manual review: **36 errors**, 29 relinked to the right work and 7 unlinked where no target is clear, all by override. Most were generic entries linked to one version; the others pointed to a part, an excerpt, an overture or an arrangement, or to another work sharing the number. Over the 559, 41 errors; 518 `catalogue_only` links remain, all checked. The two Open Opus duplicates linked to the same MusicBrainz work (Ravel's Sonatine 5086 → 5113, Stravinsky's Three Little Songs 22390 → 22442) are merged by `[[merge]]` override.
- **Version rule (Elie, 2026-12-16).** It replaces the "original root" choice of the manual review. A generic Open Opus entry goes to the version usually performed: the one MusicBrainz marks "most often performed", "commonly performed", "standard" or "generic", or its catch-all entity for unknown editions; otherwise to the final version of the revision chain. An entry whose title names a version keeps it, including a catalogue number that belongs to one version only (HWV 7 against HWV 7b, TrV 168 against 168a, S. 170a against S. 171, BWV 659a). A later version marked rare, less common, simplified or uncommon is not taken, nor another scoring (Saint-Saëns op. 16 against 16b) or a completion by another hand, except the Requiem K. 626, linked to its completed form by Elie's decision. Applied to every link with a revision chain after the end-of-stage audit: 47 relinked (among them Tchaikovsky's Piano Concerto no. 1 to the 1888 version, the Rococo Variations to Fitzenhagen's version, Brahms op. 8 to the 1889 revision, the Requiem K. 626 and Bruckner's Symphony no. 7 to the entity for unknown editions, Liszt's songs to their final versions).
- **Other corrections of the audit (2026-12-16).** Seven links pointed to the wrong level or to a work sharing a wrong Open Opus number and are relinked (Tremori al braccio RV 799, the Tobacco song BWV 515a, Montparnasse FP 127, Jünglingswonne D. 983, Gesanges Erwachen WoO 21, The Starlight Express op. 78, Gramachree Hob. XXXIa:13a); four have no clear target and are unlinked (BWV 373, WWV 105, Pater noster S. 41/1, Bessy Bell Hob. XXXIa:38).
- **Popular unlinked works (2026-12-16).** The 153 popular or recommended entries of the 55 that had no link were read one by one against their MusicBrainz candidates, with the criteria of the manual review and the version rule: 148 get a `[[link]]` (operas to the original-language main work rather than a translated version, collection items such as the Ring operas, the Chopin ballades and the Water Music suites to their own entity, Bruckner symphonies to the edition MusicBrainz marks as generic, the composer's own form when the popular orchestration is by another hand: Pictures at an Exhibition, Night on Bald Mountain, Invitation to the Dance). Four targets are MusicBrainz works the classifier marks `noise` because their title is only in Cyrillic or MusicBrainz does not credit the composer (Boris Godunov, Khovanshchina, the Golden Cockerel suite, Albinoni's Adagio). Two entries were duplicates and are merged instead (Slavonic Dances op. 72 B. 145, 22350 into 22291; Liebesträume S. 541, 24001 into 24072). Three were left unlinked: Rhapsody in Blue (MusicBrainz has the 1924 two-piano manuscript as the work and the usual versions as Grofé arrangements), the Carmen suites (Guiraud's), Schubert's Marche militaire no. 1 (Open Opus says D-flat major, MusicBrainz D major; linked afterwards, see below). Six more links come from duplicates merged by `duplicate_rule_v2`, whose only flag was `duplicate_landing` (Fauré op. 84, BWV 493, RV 553, Respighi P. 40, FP 79, Hob. II:29).
- **Last data corrections (Elie, 2026-12-16).** Schubert's Marche militaire no. 1 (21449) is linked to D. 733 no. 1 (`183d925e`), and its key conflict (D-flat major in Open Opus, D major in the MusicBrainz title, no key attribute) is kept by a `[[conflict]]` override. Boris Godunov, Khovanshchina, the Golden Cockerel suite and Albinoni's Adagio were checked again: each points to the main work, not to another hand's orchestration or revision. The first three are credited to their composer (Boris: Mussorgsky's 1872 version, from which Rimsky-Korsakov's revision hangs; Khovanshchina: the opera, with Rimsky-Korsakov's and Shostakovich's orchestrations as separate works; the suite is Rimsky-Korsakov's own). The Adagio is the only MusicBrainz work for the piece; MusicBrainz credits Giazotto and gives Albinoni only as a former attribution, and the link is kept. Mahler's Symphony no. 10 (7272) moves from the original incomplete version to the generic catch-all entity (`ce9ab8fa`, two movements in MusicBrainz: Adagio and Purgatorio), by the version rule. Haydn's 'Sleep'st thou, or wak'st thou' (25485) is unlinked: its number lands on 'Ay waking, O!'.

### 6.10 SQLite catalogue for the iOS app (planned, 2026-12-16)
Not built yet. A new pipeline step, `phony-data sqlite`, reads the JSON export (which stays the source of truth) and writes one read-only SQLite database into `data/build/`, bundled into the iOS app.
- **Content.** Composers, works (with `redirect_to`), movements, catalogue references, instruments, conflicts and the redirect table, from the export only. Not carried: `links` (stored in the export, unused by the app) and sources constant across rows, which are documented once. Per-field sources that vary between rows are kept.
- **Search.** An FTS5 table built from the export's search text and alternative titles, tokenizer `unicode61 remove_diacritics 2`. The app adds the query rules of `product.md` (stop words, catalogue prefix joined to its number, prefix match, popular and recommended works first).
- **Manifest (audit recommendation).** The export manifest and the database both carry a schema version and a content digest (SHA-256 of the exported files in a fixed order, excluding the generation time), so that the app and `check-export` can tell two catalogues apart.
- **Checks.** Row counts equal the export's, every redirect target exists, an FTS query finds known works by catalogue number and without diacritics (`dvorak`), and the database opens read-only.

## 7. Data model
Superseded for V1 by 5b and 6.8: a work's permanent identifier is its Open Opus ID; every enriched field is nullable and names its source in `sources`; duplicates are reversible redirects (`redirect_to`, `redirects.json`); human corrections live in `decisions/overrides.toml`. Deterministic UUIDs, per-work enrichment states and confidence values were deferred to a Supabase stage that was dropped on 2026-12-16: the iOS app reads a bundled SQLite catalogue (6.10) and keeps personal data in SwiftData with CloudKit (`product.md`).

## 8. Incremental pipeline (hard requirement)
Adding a composer requires no re-download of existing catalogues, no reprocessing of other composers and no identifier change. Adding an ID to the priority list and running `size`, `fetch`, `classify`, `match` and `export` enriches that composer only: raw pages are per artist and append-only, every stage writes one file per composer and skips a composer whose inputs and version are unchanged, and the export derives each composer's file from that composer's inputs only. `tests/test_incremental.py` builds an export, enriches one more composer, and asserts that every other composer's work file is byte-identical, that their composer records and search rows are unchanged, and that no work identifier changes. There is no server database: the SQLite catalogue (6.10) is rebuilt whole from the export, and personal records live on the user's devices and iCloud, pointing at the permanent Open Opus IDs.

## 9. Roadmap
Steps 1 to 8 of the original plan are done (sections 6.1 to 6.7). The lighter V1 (5b) replaced steps 9 to 14 on 2026-12-15:
1. Download of the 49 remaining priority composers with `series-rels` and `url-rels`, then of the six pilots with the same includes — done.
2. Classification and matching of the 55 with matcher 1.1 (frozen) — done.
3. Tier-1 check and link acceptance — done (6.9): tier 1 without a review flag, with `link_basis` telling series-confirmed from catalogue-only links; manual review of Mahler, Ravel, Franck and Stravinsky.
4. Enrichment of linked works and the app export — done (6.8); duplicate redirects by rule; overrides applied last.
5. Short report — `docs/data-report.md` (first written in the README).

Deferred to a V2: links beyond tier 1 for the 51 other priority composers, Stravinsky's K numbers (absent from Open Opus titles); formal precision measurement, new matching rules, Wikidata instrumentation, the detailed report. PostgreSQL and the Supabase stage are dropped (2026-12-16).
6. End-of-stage audit and its corrections — done (6.9, 2026-12-16).

Next: the SQLite catalogue step (6.10), then the iOS app (`docs/product.md`).

## 10. Specifications for the remaining steps
Superseded by 5b on 2026-12-15. What was built is described in 6.1 to 6.9; the original specifications for steps 3 to 14 (classification, matching, precision protocol, retrieval, enrichment, duplicates, PostgreSQL, final report) remain in git history, for instance at commit ce0ad0e.

## 11. Gates
Stop and ask Elie, in French and briefly, only here:
- **G0** at the start: the MusicBrainz contact and the network test.
- **G1** before the bulk download: the v1 to v2 comparison, pilot results on six composers, the strategy comparison, the exact request volume, the ensemble-convention question.
- **G2** before installing system software (Docker or anything system-wide).
- **G3** for musical judgement: ambiguous matches or duplicates, batched.
- **G4** at the end: the final report. The iOS app starts only after his go.

## 12. Out of scope
The iOS app itself (`product.md`), any server or cloud resource (the app uses only the user's iCloud), durations, premiere dates, recordings, deep enrichment of the 165 other composers, bulk portrait downloads, MusicBrainz tags, genres, ratings and annotations.

## 13. Commands
```sh
uv sync                                    # create .venv with Python 3.14 and dev tools
uv run phony-data normalize                # normalization v2, all composers (skips unchanged)
uv run phony-data normalize --composer 196 # one composer
uv run phony-data compare-normalization    # v1 to v2 comparison report
uv run phony-data classify                 # classify cached MusicBrainz works of the 55 (skips unchanged)
uv run phony-data match                    # match Open Opus entries to classified works (skips unchanged)
uv run phony-data report-matching          # matching report with v1 comparison and review list
uv run phony-data size --priority          # count each priority composer's MusicBrainz works (one request each, resumable)
uv run phony-data fetch --composer 87      # download a composer's works into the raw cache (resumable)
uv run phony-data precision-sample --name dev1 --composer 87 --total 200 --seed 1  # sample and packets
uv run phony-data precision-score --name dev1  # score against decisions/precision/dev1.json
uv run phony-data request-stats --minutes 5    # throttled share of MusicBrainz requests per window
uv run phony-data export                   # app export into data/build/export (applies decisions/overrides.toml)
uv run pytest && uv run ruff check . && uv run ruff format --check . && uv run mypy && uv run phony-data check-export
/usr/bin/python3 scripts/normalize_catalog.py --output-dir /tmp/v1  # v1 regression check (compare with data/normalized/)
```
