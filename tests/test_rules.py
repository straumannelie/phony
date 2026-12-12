import pytest

from phony_data.rules.forms import classify_form, work_number
from phony_data.rules.instruments import concertant_form, ensemble_convention, instruments_in, solo_instruments
from phony_data.rules.keys import parse_key
from phony_data.text import fold, soft_fold


@pytest.mark.parametrize(
    ("title", "tonic", "mode", "rejected"),
    [
        ('Symphony no. 4 in E flat major, WAB 104, "Romantic"', "E-flat", "major", None),
        ("Concerto in G for 2 Violins, Viola, and Continuo, T.Si8", "G", None, None),
        ("Moderato in Do minore, Torino, Bibl. Nazionale Universitaria", "C", "minor", None),
        ("Trumpet Concerto in E or Eb, WoO1, S.49", None, None, "alternative_keys"),
        ("Ordre 19 in D minor or D", None, None, "alternative_keys"),
        ("Fugue no. 22 en Si Bémol Mineur, BWV.891", "B-flat", "minor", None),
        ("Missa in c-Moll, K. 427/417a ('Große Messe')", "C", "minor", None),
        ("Allegretto in A major, JS.17 and Più lento in F major, JS.149", None, None, "several_keys"),
        ("Variations in a Popular Style", None, None, None),
    ],
)
def test_keys(title: str, tonic: str | None, mode: str | None, rejected: str | None) -> None:
    result = parse_key(title)
    assert (result.key.tonic if result.key else None) == tonic
    assert (result.key.mode if result.key else None) == mode
    assert result.rejected == rejected


@pytest.mark.parametrize(
    ("title", "form"),
    [
        ("Songs without Words, Book 1, op. 19b", "Song without words"),
        ("Wild with passion, song for high voice and piano", "Song"),
        ("Sinfonia in E minor, RV.134", "Sinfonia"),
        ("Overture, Elegy, and Rondo", "Overture"),
        ("Magnificat Fugue, for organ in tone 5, no. 1, T. 153", "Fugue"),
        ('Canon and Gigue in D major, for 3 violins and continuo, T.337, "Pachelbel\'s Canon"', "Canon"),
        ("Rhapsody-Concerto for Viola and Orchestra, H.337", "Rhapsody"),
        ("Das Rheingold, WWV 86a", None),
        ("Marvelous Invention, for voice and piano", None),
    ],
)
def test_forms(title: str, form: str | None) -> None:
    assert classify_form(soft_fold(title)) == form


def test_work_number_is_not_an_opus_sub_number() -> None:
    assert work_number("Piano Concerto in G major, K.107 no. 2") is None
    assert work_number("Clarinet Concerto no. 1 in F minor, J.114, op. 73") == "1"


def test_alto_is_a_voice_not_a_viola() -> None:
    folded = fold("Federico's Little Songs for Children, for soprano, flute, piccolo, alto flute, bass flute, and harp")
    assert instruments_in(folded) == ["Flute", "Piccolo", "Harp"]


def test_solo_found_whenever_a_concertant_word_is_present() -> None:
    title = fold("Rhapsody-Concerto for Viola and Orchestra, H.337")
    assert solo_instruments(title, "", concertant_form(title)) == ["Viola"]


def test_piano_trio_gets_conventional_strings_only_by_convention() -> None:
    folded = fold("Piano Trio no. 3 in D minor")
    assert instruments_in(folded) == ["Piano"]
    assert ensemble_convention(folded, "Romantic") == ("piano trio", ["Piano", "Violin", "Cello"])


def test_convention_skipped_when_scoring_is_explicit_or_epoch_excluded() -> None:
    assert ensemble_convention(fold("Piano Trio in G minor, for flute, cello and piano"), "Romantic") == (None, [])
    assert ensemble_convention(fold("String Trio in G major"), "Classical") == (None, [])
    assert (
        ensemble_convention(fold('String Quartet no. 12 in F, op. 96, "American"'), "Romantic")[0] == "string quartet"
    )
