# Phony

Private classical-music discovery journal (Letterboxd-like) for Elie, as a native iOS app (SwiftUI, Swift 6, iOS 26; decided 2026-12-16). This repository holds the Python data pipeline that builds its catalogue and the app (`ios/Phony`, Xcode project created by Elie on 2026-12-18). The data milestone and the SQLite catalogue step are done (`docs/history.md`, `docs/data-pipeline.md` 6.10). The app's step 1, foundations with deliberately raw screens, is done (2026-12-18, `docs/product.md`). TestFlight was prepared on 2026-12-22, before the design step (version 0.1, provisional icon); Elie uploads the build himself. The design step runs in phases 1a, 1b, then 2 to 6; phases 1a and 1b are done (2026-12-23), phases 2, 3, 4 and 5 on 2026-12-24, and the next phase starts on Elie's go; its decisions are in `design/DECISIONS.md`, which prevails over `design/DESIGN.md` and `design/Tokens.json`.

## Non-negotiable rules
- Talk to Elie in French. Code, docs, commit messages and application data in English.
- Work through the roadmap without asking for confirmation; stop only at the gates below.
- Never invent metadata. Unknown stays `null`; every value traces to a source record. Never fill gaps from general knowledge.
- Frozen, read-only: `scripts/*.py`, `data/processed/**`, `data/normalized/**`, `data/enriched/**`, `data/musicbrainz/pilot/**`. `data/raw/**` is append-only. New pipeline code in `src/phony_data/`, new outputs in `data/build/`.
- Python: strict typing, tests on business logic, Ruff, mypy strict. No comments in code: names, types, tests and `docs/` explain. Small diffs and commits.
- Swift: Swift 6 with strict concurrency, no external dependency (Apple frameworks and the system SQLite only), no comments, `swift-format` (`ios/.swift-format`), Swift Testing tests on all business logic.
- Tests use small extracts of the real files with their real IDs; never a fictitious catalogue. Swift tests read the bundled catalogue.
- No secrets, personal configuration, personal email addresses or absolute home paths in git: the repository is public. The MusicBrainz contact comes from `PHONY_CONTACT` (environment or the ignored `.env`). Commits use Elie's GitHub noreply address, set in this repository's git config.
- Report honestly which checks ran and their results.

## Publication
- The only remote is `origin`, the public repository github.com/straumannelie/phony. Push to it after each finished step, and only once tests, `check-export`, `check-sqlite`, Ruff (lint and format) and mypy are green, and, when `ios/` changed, `swift-format` and the Xcode tests on the simulator.
- Any other publication stays forbidden: no other repository, no deployment, no cloud project, no sign-up, no TestFlight or App Store upload without Elie's explicit direction. Ask before installing system-level software.

## App direction (2026-12-16)
- SwiftUI, Swift 6, iOS 26. Personal data in SwiftData synchronised by CloudKit (iCloud). No React, Supabase, hosting or sign-in.
- Tooling constraint (Elie, 2026-12-18): Xcode 26.3, deployment target iOS 26; never change the Xcode version. Elie's iPhone runs iOS 27, which Xcode 26.3 cannot install to by cable, and he has no administrator rights to install Xcode 27. So development and tests run on the simulator only (iOS 26.3 runtime, iPhone 17), and the iPhone gets the app through TestFlight in a later step. Never claim a device test.
- CloudKit is activated (container `iCloud.com.straumannelie.Phony`, 2026-12-22). Phase 1a added `Profile` and three `WorkRecord` dates: no TestFlight build with that model before Elie redeploys the production schema, planned in phase 6 just before TestFlight; recall it in the phase 6 report. The development schema comes from the debug-only `-phony-initialize-cloudkit-schema` launch argument; Elie deploys it to production in the CloudKit console (`docs/product.md`).
- The catalogue is a read-only SQLite database with FTS5 search, generated from the JSON export by a pipeline step; the JSON export stays the source (contract in `docs/data-pipeline.md` 6.8).
- The database is never committed. `uv run phony-data sqlite --install` copies it into `ios/Phony/Phony/Resources/` (the target's synchronised source folder) and writes `ios/catalogue.sha256`, which is committed; the Xcode build runs `ios/verify_catalogue.sh` in its first build phase and never Python (6.10).
- CloudKit has no unique constraints: one record per work is guaranteed by code, with a merge; records of a redirected work are migrated.
- A work's permanent ID is its Open Opus ID; the app sticks to the bundled catalogue (manual additions dropped, 2026-12-23); enriched fields are nullable and a null field is not displayed.

## Data decisions still in force
- Matcher 1.1 is frozen at tag `matcher-1.1`; change it only for a real bug, then check again.
- Tier-1 links without a review flag are accepted, each with `link_basis` (`series_confirmed`, `catalogue_only`, `manual_review`); other candidates are kept in a file, unlinked.
- Human corrections go to `decisions/overrides.toml`, applied last.

## Gates (stop and ask, briefly, in French)
G2 before installing system software or downloading a simulator runtime; G3 for musical judgement calls, batched; G4 (start of the iOS app) passed on 2026-12-18. Each app step ends with checks, commit, push and a short summary, then stops for Elie's go.

## Commands
```sh
uv sync
uv run phony-data --help
uv run pytest && uv run ruff check . && uv run ruff format --check . && uv run mypy && uv run phony-data check-export && uv run phony-data check-sqlite
xcrun swift-format lint --strict --recursive --configuration ios/.swift-format ios/Phony
xcodebuild test -project ios/Phony/Phony.xcodeproj -scheme Phony -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath ios/build/DerivedData -parallel-testing-enabled NO
```

## Pointers
- `docs/history.md`: five-minute overview of the project and its decisions.
- `docs/data-pipeline.md`: sources, audit, decisions, stages, specifications, gates.
- `docs/product.md`: product scope, iOS architecture and milestones.
- `design/DECISIONS.md`: Elie's design decisions, model changes and phases; prevails over `design/DESIGN.md` (visual guide) and `design/Tokens.json`. `design/References/` stays local, ignored by git, and never goes into the iOS target.
- `docs/data-report.md`: data figures, link checks, known limits and every pipeline command (the README stays short).
- `config/`: priority composers and catalogue-system registry. `decisions/`: versioned human decisions.
