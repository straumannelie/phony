from pathlib import Path

import pytest

from phony_data.export.nationalities import NationalityError, load_nationalities, parse_nationalities

REPO = Path(__file__).resolve().parent.parent
TABLE = REPO / "decisions" / "composer_nationalities.toml"
SAMPLE = """
[[composer]]
id = "87"
name = "Johann Sebastian Bach"
nationality = "German"
source = "wikipedia_first_sentence"
evidence = "Wikipedia: German; Wikidata description: German composer (1685-1750); citizenships: Holy Roman Empire"
status = "clear"

[[composer]]
id = "196"
name = "Wolfgang Amadeus Mozart"
nationality = "Austrian"
source = "wikidata_description"
evidence = "Wikipedia: Classical; Wikidata description: Austrian composer; citizenships: Salzburg"
status = "to_decide"
"""


def test_only_clear_or_decided_values_are_exported() -> None:
    found = parse_nationalities(SAMPLE)
    assert found["87"].exported == "German"
    assert found["196"].exported is None
    decided = parse_nationalities(SAMPLE.replace('status = "to_decide"', 'status = "decided"'))
    assert decided["196"].exported == "Austrian"


def test_invalid_tables_are_refused(tmp_path: Path) -> None:
    with pytest.raises(NationalityError, match="status"):
        parse_nationalities(SAMPLE.replace('status = "clear"', 'status = "maybe"'))
    with pytest.raises(NationalityError, match="twice"):
        parse_nationalities(SAMPLE + SAMPLE.split("[[composer]]")[1].join(["[[composer]]", ""]))
    path = tmp_path / "nationalities.toml"
    path.write_text(SAMPLE, encoding="utf-8")
    with pytest.raises(NationalityError, match="183"):
        load_nationalities(path, ["87", "196", "183"])
    assert load_nationalities(tmp_path / "absent.toml", ["87"]) == {}


def test_the_versioned_table_covers_the_220_composers() -> None:
    found = parse_nationalities(TABLE.read_text(encoding="utf-8"))
    assert len(found) == 220
    assert all(n.value for n in found.values())
    assert all(n.exported for n in found.values())
    assert (found["196"].status, found["196"].exported) == ("decided", "Austrian")
    assert found["50"].exported == found["117"].exported == "Franco-Flemish"
    assert found["130"].exported == "English"
