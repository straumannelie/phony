# Phony

Private, mobile-first classical-music discovery journal (Letterboxd-like) for Elie. Current milestone: data engineering, cut down to a lighter V1 on 2026-12-15 (`docs/data-pipeline.md` section 5b overrides older plans). The frontend milestone (`docs/product.md`) starts in a new session after the V1 export and README report.

## Non-negotiable rules
- Talk to Elie in French. Code, docs, commit messages and application data in English.
- Work through the roadmap without asking for confirmation; stop only at the gates below.
- Never invent metadata. Unknown stays `null`; every value traces to a source record. Never fill gaps from general knowledge.
- Frozen, read-only: `scripts/*.py`, `data/processed/**`, `data/normalized/**`, `data/enriched/**`, `data/musicbrainz/pilot/**`. `data/raw/**` is append-only. New code in `src/phony_data/`, new outputs in `data/build/`.
- Strict typing, tests on business logic, Ruff, mypy strict. No comments in code: names, types, tests and `docs/` explain. Small diffs and commits.
- Tests use small extracts of the real files with their real IDs; never a fictitious catalogue.
- No secrets, personal configuration or absolute home paths in git. The MusicBrainz contact comes from `PHONY_CONTACT` (environment or the ignored `.env`).
- No external side effects: no push, no cloud project, no deployment, no sign-up. Ask before installing system-level software.
- Report honestly which checks ran and their results.

## Lighter V1 (2026-12-15)
- Matcher 1.1 is frozen at tag `matcher-1.1`; change it only for a real bug, then check again.
- Tier-1 links without a review flag are accepted, each with `link_basis` (`series_confirmed`, `catalogue_only`, `manual_review`); Respighi's links without a series need a check by hand (`docs/data-pipeline.md` 5b item 11, 6.9); other candidates are kept in a file, unlinked.
- The app reads the generated export (contract in `docs/data-pipeline.md` 6.8); a work's permanent ID is its Open Opus ID; enriched fields are nullable.
- Human corrections go to `decisions/overrides.toml`, applied last.

## Gates (stop and ask, briefly, in French)
G1 before the bulk MusicBrainz download; G2 before installing system software (PostgreSQL, Docker…); G3 for musical judgement calls, batched; G4 final report before any frontend work.

## Commands
```sh
uv sync
uv run phony-data --help
uv run pytest && uv run ruff check . && uv run ruff format --check . && uv run mypy && uv run phony-data check-export
```

## Pointers
- `docs/data-pipeline.md`: sources, audit, decisions, stages, specifications, gates.
- `docs/product.md`: product scope and the next milestone.
- `config/`: priority composers and catalogue-system registry. `decisions/`: versioned human decisions.
