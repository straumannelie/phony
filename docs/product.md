# Phony — Product

## Product
Phony is a private classical-music discovery journal, inspired by Letterboxd, for one person initially. It is a native iOS app (direction set by Elie on 2026-12-16; it replaces the earlier web plan). Its primary purpose is to record distinct musical works discovered, not to count plays or track recordings. The UI language is English. Retain original musical titles and movement names as provided by sources. Do not invent catalogue facts or personal activity.

## Agreed product scope
- A work can be marked discovered once, with an optional rating, optional discovery date, optional note and an independent `heard_live` flag. Re-discovery updates the same record; no repeat-listen history. No distinction between hearing a whole work and hearing a movement.
- Four ratings: 😐 Not for me; 🙂 Enjoyed it; 😍 Loved it; ❤️ Masterpiece. Labels are working English translations. A discovered work may be unrated. Undiscovered is a separate state. Only the fourth rating belongs to Masterpieces; no extra favourite-work tier.
- Favourite movement(s), optional, not per-movement ratings. A favourite movement is stored as the movement's MusicBrainz ID plus a copy of its title, so it survives a catalogue refresh. If the catalogue has no movements for the work, allow an explicitly user-entered movement label (e.g. II — Andante) without pretending it is verified catalogue data. Keep personal notes separate from catalogue metadata.
- To Listen: add/remove works independently; when marking discovered, remove from To Listen by default (working UX choice). A discovered work may be added back if desired, without counting another discovery.
- Top 4 composers: manually selected and ordered, maximum four, not inferred from listening statistics.
- Journal: only discoveries with a user-supplied date; no automatic date when the user leaves it empty. Use date-only ISO strings and local calendar dates.
- Stats: distinct discovered works, distinct composers discovered, masterpieces, heard-live works, counts by era/form and dated discoveries over time. Do not count repeat listens or fabricate listening duration. Clearly label catalogue totals as entries, not an exhaustive oeuvre.
- Daily discovery (Elie, 2026-12-16): first a composer drawn at random among the 55 priority composers, then a work drawn at random among that composer's undiscovered works; no era, genre, popularity or taste weighting. A composer with no undiscovered work left is skipped; show an empty state when nothing is left. The selection is stored for the user's local calendar day, synchronised through iCloud so that every device shows the same work, and stays stable even when marked discovered that day. No forced reroll.
- Composer detail: portrait, name, years, era, nationality, short bio if available with attribution, counts/progress, searchable/filterable works. Essential works (Open Opus `recommended`, then `popular`) come first in the works list. Nationality is displayed only: no filter and no statistic on it. The "priority" status of a composer is never shown. No individual biography timeline. Optional global composer lifespan timeline in Composers, filterable by era; defer until after the first functional slice if needed.
- Unknown metadata: a null field is not displayed at all. Never show "N/A", "Unknown" or a placeholder value.
- Spotify and YouTube: external search links based on composer and work title, not a playback or account integration.
- Manual catalogue additions (works missing from Open Opus) and export of personal records belong to V1 before production use. The export is a JSON file of all personal data, the user's way out of the app. Personal custom lists, interpretations/recordings, streaming-account integrations and repeat plays are not part of this first implementation (repeat-play tracking is not a planned feature).
- Sharing: later, with one person, through TestFlight. No public App Store release is planned.

## Navigation
Five tabs in a SwiftUI `TabView`:
1. Home — daily discovery, latest dated discoveries, empty state and quick access.
2. Composers — list or portrait gallery, search, era filters, composer detail.
3. Add — fast search to select a work and log/edit discovery.
4. Explore — search all works; filters for era, broad genre, form, instrument/solo instrument and discovered status. Unknown metadata stays unknown.
5. Library — Top 4, Masterpieces, To Listen, all discoveries, Journal, Stats.

Work detail: composer, title, known metadata, discovered/rating controls, favourite movements, live, date, note, To Listen and external search links.

## Design
Name: Phony (wordmark `phony.` in lowercase editorial serif, with full stop). App icon: authentic musical piano dynamic (SMuFL dynamicPiano / U+E520 in a compatible music font), not a generic treble clef or a normal italic p. For icon assets, use an appropriately licensed glyph (e.g. Bravura under its font licence) and document attribution; don't download arbitrary assets without checking rights. A placeholder wordmark is fine during development.

Starting design direction (not locked): restrained editorial music journal, warm ivory #F4F0E7, ink #292822, muted burgundy #813B36, fine dividers, serif headings, legible sans-serif body. Follow the iOS Human Interface Guidelines for navigation, controls, Dynamic Type, VoiceOver labels, safe areas and touch targets. Avoid gradient-heavy dashboard aesthetics, decorative icons and gratuitous animation. Light first; dark mode when it can be done well. No fake ratings, biographies or example counts in the actual UI. Empty states should feel intentional.

## Data the application receives
The data milestone (see `data-pipeline.md`) produces the catalogue: 220 composers and 25,195 Open Opus entries, each with a permanent identifier (its Open Opus ID), nullable enriched metadata with provenance, catalogue references, movements where MusicBrainz provides them, and redirects for merged duplicates. The JSON export (`data-pipeline.md` 6.8) stays the source of truth; the app embeds a read-only SQLite database generated from it. Personal records point at permanent work identifiers and are never touched by catalogue refreshes.

## Architecture
Retained from the end-of-stage audit (Elie, 2026-12-16): content digest and schema version in the manifest, favourite movements by MusicBrainz ID plus title, a separate ID space for manual additions, no `links` nor constant sources in the app database, cached portraits with a fallback, and the search rules below.

- **Platform.** SwiftUI, Swift 6 (strict concurrency), deployment target iOS 26. The Apple Developer account is paid; its activation is in progress. The Xcode project will live in its own folder of this repository, leaving pipeline code and data intact.
- **No server.** No React, no Supabase, no hosting, no sign-in screen and no account of our own. The only cloud service is the user's iCloud, through CloudKit.
- **Catalogue.** A read-only SQLite database bundled with the app, generated by a new Python pipeline step from the JSON export (`data-pipeline.md` 6.10). Full-text search uses FTS5 with diacritics removed (`unicode61 remove_diacritics 2`). The database does not carry `links` (stored in the export, unused by the app) nor sources that are the same for every row; per-field provenance that varies is kept. A new catalogue ships with a new app build; the database's `meta` table gives a content digest and a schema version, which the app checks at launch (a new digest triggers the redirect migration below). The app opens the file read-only, from the bundle.
- **Personal data.** SwiftData models synchronised by CloudKit (private database). CloudKit does not allow unique constraints, so "one record per work" is guaranteed by code: lookups go through one repository, and after each sync records that share a work ID are merged deterministically (provisional rule: filled fields win over empty ones, the latest modification wins for conflicting values, a discovery is never lost). The daily discovery is a synchronised record keyed by local date, merged the same way. Every model property is optional or has a default, as CloudKit requires.
- **Redirects.** When a catalogue update redirects a work (`redirect_to`), the app migrates the personal records that target it to the surviving work at launch, merging with an existing record by the same rule. Favourite movements keep their MusicBrainz ID and copied title, so they survive a relink.
- **Manual additions.** Works added by the user live in the personal store, in an ID space distinct from Open Opus IDs (provisionally a prefixed UUID such as `user:<uuid>`), so they can never collide with a catalogue ID.
- **Portraits.** Open Opus portrait URLs are loaded on demand, cached on device, and replaced by a fallback image when missing or offline. They are not bundled.
- **Search in the app.** On top of FTS5: stop words are ignored (provisional list: English, French and German articles and prepositions); a catalogue prefix and its number are joined (`kv 466`, `k. 466` and `K466` find the same work); a prefix match on the last word; popular and recommended works rank first.
- **Export of personal data.** A JSON file of every personal record (discoveries, ratings, notes, To Listen, Top 4, favourite movements, manual additions, daily discoveries), shared through the iOS share sheet.
- **Source attribution.** An About screen credits Open Opus (public domain data), MusicBrainz (CC0), Wikipedia (CC BY-SA 4.0, with the revision link, attribution and licence link of each biography) and Wikidata (CC0). Do not assume portraits are licensed for redistribution: link them, do not bundle them.

## Milestones
1. **Data engineering — done** (`data-pipeline.md`, `history.md`). Ended with the end-of-stage audit and its corrections on 2026-12-16.
2. **SQLite catalogue step — done (2026-12-18).** `phony-data sqlite` and `phony-data check-sqlite` (`data-pipeline.md` 6.10): 14.8 MB, every search check passes.
3. **iOS app, first functional slice.** Starts only after Elie's go. Create the Xcode project; load the bundled catalogue; build the five tabs, Home (stable daily discovery), Composers list and detail, searchable Explore and Add, work detail and discovery form, Library with persisted discoveries, Masterpieces and To Listen; SwiftData with CloudKit sync, the one-record-per-work merge and redirect migration. Test search (`mozart k466`, `kv 466`, `dvorak`, `elgar violoncelle`), null fields, multi-soloist works, empty states, stable day selection and merge after sync, with unit tests on the personal-data logic and search. Report which checks ran (build, tests, simulator, device) and do not claim device testing that was not performed.
4. **TestFlight** for one person, later.

## Working conventions
Keep user-facing copy in English; discuss development in French with Elie. Prefer small, testable changes and concise progress summaries. Ask only when a decision genuinely blocks implementation. Distinguish user-approved decisions from provisional design/technical defaults. Do not fabricate facts, completion, tests, or data. No destructive changes to existing assets. No secrets in code, logs, repo or screenshots. Do not request elevated permissions or bypass safety prompts.
