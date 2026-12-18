# Phony

I want a personal Letterboxd for classical music. I want to keep track of the works I discover, rate them, remember my favourite movements, and know what I still have to listen to. Phony is that app. It's for me (and for my dad), on iPhone.

## What the app does
- One work to discover each day.
- My library: what I've discovered, my ratings and notes, what's left to listen to.
- A page for each composer and each work.

The idea is rich data behind a simple interface.

## Why so much work on data
Classical-music catalogues are messy. One work can exist in several versions, revisions and arrangements. Catalogue numbers (BWV, K., D., op.) are written in many ways, and sources sometimes disagree on them. Movements are listed differently from one source to the next.

A journal of discoveries is only useful if it points at the right work. So I chose lower coverage I can trust over data that looks complete but is partly made up. When something is unknown, it stays empty. Every value says where it comes from.

## Where I am
The data part is done: 220 composers and about 25,000 works. About 7,200 of them are linked to MusicBrainz, which adds catalogue numbers, composition dates and, for about 3,900, their movements.

The native iOS app, in SwiftUI, with my data synced through iCloud, has started: its foundations are in `ios/`.

## For the curious
The pipeline is in Python. It reads the Open Opus catalogue and cleans the titles (form, key, instruments, catalogue numbers). Then it downloads the MusicBrainz works of the 55 composers I care most about and matches them by catalogue number. It writes a JSON export where each field names its source. My manual corrections live in `decisions/overrides.toml`. A last step turns the export into the read-only SQLite database the app will ship with (about 15 MB, with full-text search).

```sh
uv sync
uv run phony-data --help
uv run phony-data export          # build the export into data/build/export/
uv run phony-data check-export    # check it against its contract
uv run phony-data sqlite --install  # build the app's SQLite catalogue and copy it into ios/Phony/Phony/Resources/
uv run phony-data check-sqlite    # compare it with the export and run the reference searches
uv run pytest && uv run ruff check . && uv run ruff format --check . && uv run mypy
```

The source data is not in the repository, so most commands need a local `data/` folder.

The SQLite database isn't in git either. I regenerate it only when the catalogue changes. `--install` copies it into the app's resources and writes its SHA-256 to `ios/catalogue.sha256`, which is versioned. The Xcode build runs `ios/verify_catalogue.sh`, which fails if the database is missing or doesn't match that digest. That way I always ship the catalogue I checked.

To go further:
- [`docs/history.md`](docs/history.md): how the project got here, in five minutes.
- [`docs/data-pipeline.md`](docs/data-pipeline.md): sources, decisions, stages and the export contract.
- [`docs/data-report.md`](docs/data-report.md): figures, checks, known limits and every command.
- [`docs/product.md`](docs/product.md): what the app does and how it will be built.

## Data and licences
The code is under the [MIT licence](LICENSE). It covers the code only. The data keeps the licence of its source:
- [Open Opus](https://openopus.org) (composers and works): public domain, CC0.
- [MusicBrainz](https://musicbrainz.org) (works, movements, catalogue numbers): CC0.
- [Wikipedia](https://www.wikipedia.org) (composer biographies): CC BY-SA 4.0.
- [Wikidata](https://www.wikidata.org) (composer identifiers and dates): CC0.

Details are in the [data report](docs/data-report.md#data-sources-and-licences).
