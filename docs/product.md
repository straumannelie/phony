# Phony — Product

## Product
Phony is a private, mobile-first classical music discovery journal, inspired by Letterboxd, for one person initially. Its primary purpose is to record distinct musical works discovered, not to count plays or track recordings. The UI language is English. Retain original musical titles and movement names as provided by sources. Do not invent catalogue facts or personal activity.

## Agreed product scope
- A work can be marked discovered once, with an optional rating, optional discovery date, optional note and an independent `heard_live` flag. Re-discovery updates the same record; no repeat-listen history. No distinction between hearing a whole work and hearing a movement.
- Four ratings: 😐 Not for me; 🙂 Enjoyed it; 😍 Loved it; ❤️ Masterpiece. Labels are working English translations. A discovered work may be unrated. Undiscovered is a separate state. Only the fourth rating belongs to Masterpieces; no extra favourite-work tier.
- Favourite movement(s), optional, not per-movement ratings. If source movement metadata is unavailable, allow an explicitly user-entered movement label (e.g. II — Andante) without pretending it is verified catalogue data. Keep personal notes separate from catalogue metadata.
- To Listen: add/remove works independently; when marking discovered, remove from To Listen by default (working UX choice). A discovered work may be added back if desired, without counting another discovery.
- Top 4 composers: manually selected and ordered, maximum four, not inferred from listening statistics.
- Journal: only discoveries with a user-supplied date; no automatic date when the user leaves it empty. Use date-only ISO strings and local calendar dates.
- Stats: distinct discovered works, distinct composers discovered, masterpieces, heard-live works, counts by era/form and dated discoveries over time. Do not count repeat listens or fabricate listening duration. Clearly label catalogue totals as entries, not an exhaustive oeuvre.
- Daily discovery: uniformly random from all eligible undiscovered catalogue entries, without era, genre, popularity or taste weighting. Store the selected entry for the user's local calendar day so it is stable across reloads, even when marked discovered that day. No forced reroll; show an empty state if all entries are discovered. Catalogue duplicates may slightly skew real-world work probabilities until reviewed; merges are redirects decided with evidence (see `data-pipeline.md`), never silent.
- Spotify and YouTube: external search links based on composer and work title, not a playback or account integration.
- Composer detail: portrait, name, years, era, short bio if available with attribution, counts/progress, searchable/filterable works. No individual biography timeline. Optional global composer lifespan timeline in Composers, filterable by era; defer until after the first functional slice if needed.
- Manual catalogue additions and export of personal records belong to V1 before production use. Personal custom lists, interpretations/recordings, streaming-account integrations and repeat plays are not part of this first implementation (repeat-play tracking is not a planned feature).

## Navigation
Five persistent bottom tabs on mobile, with an adaptive desktop layout:
1. Home — daily discovery, latest dated discoveries, empty state and quick access.
2. Composers — list or portrait gallery, search, era filters, composer detail.
3. Add — fast search to select a work and log/edit discovery.
4. Explore — search all works; filters for era, broad genre, form, instrument/solo instrument and discovered status. Unknown metadata stays unknown.
5. Library — Top 4, Masterpieces, To Listen, all discoveries, Journal, Stats.

Work detail: composer, title, known metadata, discovered/rating controls, favourite movements, live, date, note, To Listen and external search links.

## Design
Name: Phony (wordmark `phony.` in lowercase editorial serif, with full stop). App icon: authentic musical piano dynamic (SMuFL dynamicPiano / U+E520 in a compatible music font), not a generic treble clef or a normal italic p. For eventual icon assets, use an appropriately licensed glyph (e.g. Bravura under its font licence), document attribution; don't download arbitrary assets without checking rights. A placeholder wordmark is fine during local development.

Starting design direction (not locked): restrained editorial music journal, warm ivory #F4F0E7, ink #292822, muted burgundy #813B36, fine dividers, serif headings, legible sans-serif body. Avoid gradient-heavy AI-dashboard aesthetics, excessive rounded cards, oversized hero sections, decorative icons and animation. Mobile first, respect safe area, comfortable touch targets, accessible labels, keyboard navigation, strong contrast. Responsive desktop, light/dark eventually; start light unless straightforward to support both well. No fake ratings, biographies or example counts in actual UI. Empty states should feel intentional.

## Data the application will receive
The data milestone (see `data-pipeline.md`) produces the catalogue the application reads: 220 composers and 25,195 Open Opus entries, each with a permanent identifier, nullable enriched metadata with provenance, catalogue references, movements where MusicBrainz provides them, and merge redirects for duplicates. Every enriched field is nullable; the application must work with incomplete metadata and must label rule-derived metadata as such. Personal records point at permanent work identifiers and are never touched by catalogue refreshes.

## Architecture and implementation approach
- React + TypeScript + Vite, Tailwind if useful. Keep the frontend in `app/` so pipeline paths remain intact. Use a simple component hierarchy and typed catalogue / personal-record models. Keep dependencies small and purposeful. Start with a local app; no Supabase account, hosting or cloud credentials required yet.
- Catalogue access: a reproducible preparation step reads the pipeline's final catalogue and emits compact runtime assets into `app/public/catalogue/`. Avoid bundling large JSON into JS, avoid rendering 25k DOM rows, and avoid sending the entire data set on every route; fetch asynchronously, cache in memory, use pagination or virtualization and measure responsiveness. A compact search index and per-composer chunks are welcome if practical. Do not fetch external metadata during app startup. External portraits need a fallback. Keep generated assets out of Git where reproducible; do not push data or code to external hosts.
- Define a personal-data repository interface separate from components. For the prototype only use localStorage with a versioned schema and safe JSON parsing, clear error handling, and an export path or warning that local data is temporary/device-specific. No fake authentication. Use one record per work ID; optional date and rating, editable note, live, favourite movements. Persist daily selection and manual Top 4. Do not silently overwrite existing records. No cloud sync in the prototype.
- Later stage: Supabase Postgres and Auth, RLS for user-specific data, migrations and seed tooling. The PostgreSQL schema produced by the data milestone is the starting point: stable UUIDs for composers and works with unique external source mappings, and a unique `(user_id, work_id)` constraint on user records. Never expose a service-role key in the browser. Do not create the cloud project, apply remote SQL, deploy or sign up for services without Elie's direction. Later add PWA installability and Mac/iPhone sync, export/import and migration of prototype personal records.
- Source attribution: Open Opus for catalogue (verify its licence and portrait reuse conditions before public distribution). For copied Wikipedia biography text, retain source link/revision, attribution, licence link and modification notice as applicable. Wikidata facts retain provenance. MusicBrainz core data is CC0. Do not assume all portraits are licensed for redistribution; the local prototype can link existing portrait URLs; do not bulk-download them.

## Milestones
1. **Data engineering (current).** Defined in `data-pipeline.md`. Ends with the final quality report and Elie's go.
2. **Frontend, first functional slice (next).** Starts only after Elie's go on milestone 1:
   1. Create the frontend under `app/`, leaving pipeline code and data intact. Write real commands in the README.
   2. Build the reproducible local catalogue preparation from the pipeline's final catalogue; validate 220 composers, 25,195 entries, unique IDs and valid relations against actual files. Show actual counts from data, not hardcoded UI metrics.
   3. Build the first functional vertical slice: five tabs, Home (stable daily discovery), Composers list and detail, searchable Explore and Add, work detail and discovery form, Library showing persisted discoveries, Masterpieces and To Listen. Manual Top 4, Journal and basic Stats use real records if included; otherwise list them as pending. No individual timeline, no recordings.
   4. Test search (`mozart k466`, `dvorak`, `elgar violoncelle`), form/instrument filters on known fields, and that a work can be marked discovered then edited without duplicate count. Check null fields, multi-soloist works, empty state, stable day selection, persistence after reload and mobile layout. Use existing data IDs, never generated fictitious catalogues. Add targeted automated tests for personal-data logic and search.
   5. Run the available checks (type check, tests, production build) and report which ran and their results. Provide the commands to run the local dev server and the local URL. Do not claim browser or device testing that was not performed. Stop for visual review; do not begin Supabase.

## Working conventions
Keep user-facing copy in English; discuss development in French with Elie. Prefer small, testable changes and concise progress summaries. Ask only when a decision genuinely blocks implementation. Distinguish user-approved decisions from provisional design/technical defaults. Do not fabricate facts, completion, tests, or data. No destructive changes to existing assets. No secrets in code, logs, repo or screenshots. Do not request elevated permissions or bypass safety prompts.
