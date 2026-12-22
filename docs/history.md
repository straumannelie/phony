# Phony — History

A five-minute overview of the project. Details, figures and every decision are in [`data-pipeline.md`](data-pipeline.md); the product is described in [`product.md`](product.md).

## Goal
Phony is a private journal of classical-music discoveries, in the spirit of Letterboxd, for one listener: mark a work as discovered, rate it, note it, keep a To Listen list, and get one work to discover each day. The app needs a catalogue it can trust. This repository first built that catalogue: 220 composers and 25,195 work entries from Open Opus, enriched with MusicBrainz, Wikipedia and Wikidata. The rule throughout: missing metadata is acceptable, wrong or invented metadata is not. Every value names its source, and unknown stays `null`.

## Timeline

**2026-12-12 — Audit and scope.** An audit of the first, script-based version measured what existed: Open Opus titles parsed by text rules, composer biographies from Wikipedia and Wikidata, and a MusicBrainz download for three pilot composers. It found catalogue systems applied to the wrong composers, numbers left unparsed, and an exact-title matching baseline that linked only 125 of 785 pilot entries (data-pipeline 4). Elie set the scope: keep every composer and entry, enrich deeply only the 55 priority composers, merge duplicates without deleting anything, keep the pipeline incremental, and aim for at least 98 % precision on accepted links (5).

**2026-12-13 — Normalization, classification, matcher and measurement.** A new pipeline (`phony-data`) replaced the scripts: normalization v2 of the Open Opus titles with a registry of catalogue systems per composer, a classifier of MusicBrainz works (work, part, version, arrangement, noise), and a matcher in tiers, catalogue number first (6.1 to 6.4). The matcher was frozen before three new composers (Bach, Schubert, Pärt) were downloaded, then measured on them by independent labelling: catalogue-number links had 5 errors in 240, the other tiers far more (6.5). Matcher 1.1 fixed the error families, chiefly by choosing the main MusicBrainz entity of a work rather than one of its versions, and was frozen at tag `matcher-1.1` (6.6). MusicBrainz overload answers (503) were measured and the download client adapted.

**2026-12-15 — Lighter V1.** To reach the app sooner, Elie cut the plan down (5b): download the 49 other priority composers, link only clean catalogue-number matches, keep other candidates in a file, unlinked, and write a JSON export for the app with a fixed contract (6.8). A check of 100 links found 3 errors, then 1 once links were restricted to numbers confirmed by a MusicBrainz series (6.9). Acceptance was then widened to every clean catalogue-number match, each link labelled with its basis (`series_confirmed`, `catalogue_only`, `manual_review`). Fixes followed for catalogue prefixes written without a dot (Scarlatti had no links at all) and for series that give a bare number. Mahler, Ravel, Franck and Stravinsky, with few clean matches, were reviewed by hand: 184 links. Human corrections live in `decisions/overrides.toml`, applied last.

**2026-12-15 — Nationalities.** Each composer received one nationality, read from the first sentence of the Wikipedia biography or the Wikidata description and checked against Wikidata citizenships: 181 clear cases, 39 decided by Elie with a written rule ([`data-report.md`](data-report.md)).

**2026-12-16 — Full review of the links.** Every `catalogue_only` link was checked on its MusicBrainz record: 41 errors over 559, all corrected or unlinked. A version rule was agreed: a generic entry goes to the version usually performed (marked standard, generic or most common), otherwise the final version; a title naming a version keeps it. 47 links were relinked by this rule.

**2026-12-16 — End-of-stage audit and corrections.** A read-only audit of the export led to a series of corrections: duplicates detected on folded titles (45 redirects), the 153 popular or recommended works without a link read one by one (148 linked), wrong-level links fixed, composer death years and name variants taken from Wikidata for search, movement titles cleaned, a `check-export` command enforcing the contract, and every filled field given its source. The last data points linked Schubert's Marche militaire no. 1 while keeping its key conflict, moved Mahler's Tenth Symphony to the generic entity, and left a Haydn song unlinked.

**2026-12-16 — Native iOS app.** Phony becomes a native iOS app: SwiftUI, Swift 6, iOS 26, personal data in SwiftData synchronised through iCloud, and the catalogue bundled as a read-only SQLite database with full-text search, generated from the JSON export. The web plan (React, Supabase, hosting, sign-in) is dropped. The repository is prepared for public release, with the code under the MIT licence.

**2026-12-18 — SQLite catalogue.** A new step turns the export into the read-only SQLite database the app will bundle: every field the app needs, the Wikipedia attributions, full-text search without diacritics on titles, catalogue numbers and composer name variants, and a content digest with a schema version. A check rebuilds every record from the database and compares it with the export, and nine reference searches (`k466`, `chostakovitch`, `boléro`…) must return the right work or composer first (data-pipeline 6.10).

**2026-12-18 — iOS app, foundations.** The Xcode project lives in `ios/Phony`. The app reads the bundled catalogue through the system SQLite with the search rules of the pipeline, keeps personal records in SwiftData (ready for CloudKit, not yet activated), and has five deliberately raw tabs to check everything end to end on the simulator. One record per work, the merge rule, redirects, the daily discovery and the JSON export are covered by Swift Testing tests on the real catalogue.

## Current state
- Export `phony_export_1`: 25,195 entries, 25,150 works after 45 duplicate redirects, 220 composers with nationality, biographies where Wikipedia has them.
- 7,230 works linked to MusicBrainz, all among the 55 priority composers: 6,295 confirmed by a series, 511 by catalogue number only (all checked by hand), 424 checked by hand. 2,033 entries keep unlinked candidates.
- Linked works carry movements (3,949) and composition dates (4,127) where MusicBrainz has them; 22 key conflicts between sources are recorded.
- `check-export` passes with 0 errors; 232 notes remain, mostly movement positions that MusicBrainz leaves empty or irregular.
- The SQLite catalogue weighs 14.8 MB (4.6 MB compressed) and `check-sqlite` passes with 0 errors.

## Known limits
- The 165 other composers have Open Opus data only: no MusicBrainz links, movements or dates.
- Links come only from catalogue numbers and from the reviews by hand; works without a number stay unlinked unless they were reviewed. Every priority composer has at least one link, but those whose titles carry no catalogue number have few, mostly their popular works linked by hand (Couperin 2, Satie 3, Mussorgsky 4, Rossini and Puccini 5).
- Open Opus titles sometimes carry wrong numbers or keys; the export keeps the title key and records disagreements instead of choosing silently.
- Duplicates are merged only with strong evidence; others may remain.
- Portraits are linked, not bundled; no licence is stated for them.

## Next steps
1. TestFlight for Elie's iPhone, prepared on 2026-12-22 before the design step (Elie uploads the build), then the app's design step after Elie's go (product.md, milestones).
2. Later: sharing with one person through TestFlight; deeper enrichment of the other composers, one at a time.
