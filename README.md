# Phony

Phony is a private, mobile-first classical-music discovery journal. This repository currently holds its data pipeline: it turns the Open Opus catalogue (220 composers, 25,195 work entries), Wikipedia and Wikidata composer data, and MusicBrainz work data into a reliable catalogue with provenance. The application itself comes next (`docs/product.md`).

## Requirements
- [uv](https://docs.astral.sh/uv/); it installs Python 3.14 and the dev tools.
- The source data under `data/` (not versioned).
- For MusicBrainz requests, a contact for the User-Agent: copy `.env.example` to `.env` and set `PHONY_CONTACT`.

## Commands
```sh
uv sync                                    # environment
uv run phony-data normalize                # normalization v2 into data/build/normalized/
uv run phony-data compare-normalization    # v1 to v2 report in data/build/reports/
uv run pytest                              # tests
uv run ruff check . && uv run ruff format --check . && uv run mypy
```

## Documentation
- `docs/data-pipeline.md`: the data milestone (sources, decisions, stages, roadmap).
- `docs/product.md`: the product.
- `CLAUDE.md`: working rules for Claude Code.
