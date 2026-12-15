import pytest

from phony_data.catalogue import Registry, canonical_number

type Expected = list[tuple[str, str, tuple[str, ...], str | None]]

CASES: list[tuple[str, str, str, Expected]] = [
    (
        "22951",
        "192",
        "Cello Concerto in A minor, Wq.170, H.432",
        [("wotquenne_cpe", "170", (), None), ("helm", "432", (), None)],
    ),
    ("3107", "39", "L'incoronazione di Poppea, SV308", [("sv", "308", (), None)]),
    (
        "14083",
        "115",
        'Canon and Gigue in D major, for 3 violins and continuo, T.337, "Pachelbel\'s Canon"',
        [("unverified_pachelbel_t", "337", (), None)],
    ),
    (
        "210",
        "3",
        "24 Caprices for Solo Violin, op. 1, MS25",
        [("opus", "1", (), None), ("moretti_sorrento", "25", (), None)],
    ),
    ("19189", "167", "Violin Concerto in A major, D.90", [("dounias", "90", (), None)]),
    (
        "24218",
        "197",
        "19 Hungarian Rhapsodies, S.244, R.106",
        [("searle", "244", (), None), ("raabe", "106", (), None)],
    ),
    ("24014", "197", "2 Czardas, for piano, S225/R45", [("searle", "225", (), None), ("raabe", "45", (), None)]),
    ("21802", "186", "A Child Is Born Unto Us, JS 142", [("js", "142", (), None)]),
    ("19884", "173", "Ancient Airs and Dances, Suite no. 1, P.109", [("pedarra", "109", (), None)]),
    ("4518", "52", "Clarinet Concerto, FS129, op. 57", [("fs", "129", (), None), ("opus", "57", (), None)]),
    ("12890", "102", "Lachrimae, for lute, P.15", [("poulton", "15", (), None)]),
    (
        "19229",
        "168",
        "Clarinet Concerto no. 1 in F minor, J.114, op. 73",
        [("jahns", "114", (), None), ("opus", "73", (), None)],
    ),
    ("18078", "162", "3 Pieces, EG 105", [("eg", "105", (), None)]),
    (
        "8619",
        "84",
        "Berceuse élégiaque, op. 42, KiV 252",
        [("opus", "42", (), None), ("unverified_busoni_kiv", "252", (), None)],
    ),
    ("27", "2", 'Symphony no. 4 in E flat major, WAB 104, "Romantic"', [("wab", "104", (), None)]),
    (
        "4129",
        "47",
        '16 Rosenkranz-Sonaten, C. 90-105, "Mystery of the Rosary Sonatas"',
        [("chafe", "90-105", (), None)],
    ),
    ("15755", "138", "Das Rheingold, WWV 86a", [("wwv", "86a", (), None)]),
    ("864", "10", "Le bourgeois gentilhomme, LWV43", [("lwv", "43", (), None)]),
    ("20029", "175", "Harold en Italie, H.68, op. 16", [("holoman", "68", (), None), ("opus", "16", (), None)]),
    ("26288", "211", "4 Czech Dances, Book 1, JB 1:107", [("unverified_smetana_jb", "1:107", (), None)]),
    ("16460", "145", "Allegretto in C minor, Hess69", [("hess", "69", (), None)]),
    ("20522", "182", "Ave maris stella, SwWV 193", [("unverified_sweelinck_swwv", "193", (), None)]),
    ("2339", "30", "Trumpet Concerto in E or Eb, WoO1, S.49", [("woo", "1", (), None), ("sachs", "49", (), None)]),
    ("1260", "14", "Adoramus te, Christe, motet, W. 9/51", [("unverified_gesualdo_w", "9/51", (), None)]),
    (
        "4239",
        "49",
        "Symphony no. 2 in B flat major, op. 19, M24",
        [("opus", "19", (), None), ("unverified_szymanowski_m", "24", (), None)],
    ),
    (
        "21133",
        "183",
        "Fantasia in F minor, D.940, op. posth.103",
        [("deutsch", "940", (), None), ("opus", "posth.103", (), None)],
    ),
    ("7516", "79", "Piano Concerto no. 3 in E flat major, op.  post.75", [("opus", "post.75", (), None)]),
    (
        "11258",
        "97",
        "Sonata in B flat major, K.248, L.S35",
        [("kirkpatrick", "248", (), None), ("longo", "S35", (), None)],
    ),
    ("13246", "105", "Cello Sonata in D minor, L.135", [("lesure", "135", (), None)]),
    ("23238", "196", "String Quartet no. 1 in G major, K.80", [("kochel", "80", (), None)]),
    ("23265", "196", "Piano Concerto in G major, K.107 no. 2", [("kochel", "107", (), "2")]),
    ("2188", "27", "Concerto in G for 2 Violins, Viola, and Continuo, T.Si8", [("talbot", "Si8", (), None)]),
    ("16710", "147", "Violin Sonata in F major, MWVQ26", [("mwv", "Q26", (), None)]),
    ("25685", "208", "Clarinet Trio no. 1 in E flat major, Hob.IV:Es1", [("hoboken", "IV:Es1", (), None)]),
    ("26008", "208", "Baryton Trios no. 107 in D major, Hob.XI107", [("hoboken", "XI107", (), None)]),
    ("6201", "67", "Giove in Argo, HWV.A14", [("hwv", "A14", (), None)]),
    (
        "8259",
        "83",
        "Overture, suite in A major, for violin, strings and continuo, TWV. 55:A4",
        [("twv", "55:A4", (), None)],
    ),
    (
        "8033",
        "83",
        "Overture, suite in A minor for 2 Recorders, 2 Oboes, Strings and Continuo, TWV.55:a4",
        [("twv", "55:a4", (), None)],
    ),
    (
        "18018",
        "162",
        'Second piano part for Mozart\'s Piano Sonata in C major, K.545, EG 113c, "For Beginners"',
        [("eg", "113c", (), None)],
    ),
    ("18858", "165", "Die Fledermaus, RV.503", [("unverified_strauss_jr_rv", "503", (), None)]),
]


@pytest.mark.parametrize(("work_id", "composer_id", "title", "expected"), CASES, ids=[c[0] for c in CASES])
def test_real_titles(registry: Registry, work_id: str, composer_id: str, title: str, expected: Expected) -> None:
    found = [(r.system, r.number, r.alternates, r.sub_number) for r in registry.parse(title, composer_id)]
    assert found == expected


def test_same_letter_is_a_different_system_per_composer(registry: Registry) -> None:
    mozart = registry.parse("String Quartet no. 1 in G major, K.80", "196")
    scarlatti = registry.parse("Sonata in B flat major, K.248, L.S35", "97")
    debussy = registry.parse("Cello Sonata in D minor, L.135", "105")
    assert mozart[0].system == "kochel"
    assert [r.system for r in scarlatti] == ["kirkpatrick", "longo"]
    assert debussy[0].system == "lesure"


def test_scarlatti_numbers_are_read_without_a_dot(registry: Registry) -> None:
    title = "Sonata in A major, K 428, L 131: Allegro"
    assert [(r.system, r.number) for r in registry.parse(title, "97")] == [("kirkpatrick", "428"), ("longo", "131")]


@pytest.mark.parametrize(
    ("composer_id", "title", "expected"),
    [
        ("196", "Violin Sonata in F major, K 57: I. Largo", ("kochel", "57")),
        ("183", "Im Frühling D 882", ("deutsch", "882")),
        ("189", "Miniatures for Two Violins and Viola, op. 75a, B 149: I. Cavatina. Moderato", ("burghauser", "149")),
        ("45", "Ascanio, R 293: Deuxième Acte", ("ratner", "293")),
        ("175", "Les Francs-Juges, H 23", ("holoman", "23")),
        ("168", "Abu Hassan, J 106", ("jahns", "106")),
        ("105", "Images, L 122: I. Gigues", ("lesure", "122")),
        ("75", "Dirge and Hymeneal, H 124", ("holst_imogen", "124")),
        ("173", "Pini di Roma, P 141", ("pedarra", "141")),
    ],
)
def test_musicbrainz_numbers_without_a_dot_are_read(
    registry: Registry, composer_id: str, title: str, expected: tuple[str, str]
) -> None:
    assert expected in [(r.system, r.number) for r in registry.parse(title, composer_id)]


def test_leading_zeros_do_not_change_a_number(registry: Registry) -> None:
    series = registry.parse("P. 016", "173")[0]
    title = registry.parse("Piano Sonata in F minor, P.16", "173")[0]
    assert (series.raw, series.number) == ("P. 016", "016")
    assert series.identifiers() == title.identifiers() == {"16"}
    assert canonical_number("kochel", "6.05") == "6.05"
    assert canonical_number("hoboken", "XVI:019") == canonical_number("hoboken", "XVI:19")


def test_unregistered_prefix_is_not_claimed(registry: Registry) -> None:
    assert [r.system for r in registry.parse("Die Fledermaus, RV.503", "165")] == ["unverified_strauss_jr_rv"]
    assert [r.system for r in registry.parse("Second piano part, K.545, EG 113c", "162")] == ["eg"]


def test_case_is_preserved_and_distinguishes_numbers(registry: Registry) -> None:
    upper = registry.parse("TWV. 55:A4", "83")[0]
    lower = registry.parse("TWV.55:a4", "83")[0]
    assert upper.identifiers() != lower.identifiers()
    assert registry.parse("Hob.IV:Es1", "208")[0].number == "IV:Es1"


@pytest.mark.parametrize(
    ("title", "number", "alternates", "sub_number"),
    [
        ('Quartet for Strings no. 1 in G major, K. 73f/80 "Quartetti Milanesi"', "73f", ("80",), None),
        ("Fugue in C minor, K. Anh. H 12,12 / 626b", "Anh. H 12,12", ("626b",), None),
        ("Divertimento in B-flat major, K. Anh. 229/439b no. 1", "Anh. 229", ("439b",), "1"),
        (
            "Divertimento No. 2 for 3 Basset Horns, K. 439b/2/KV Anh 229/2: IV. Minuetto & Trio",
            "439b",
            ("Anh 229",),
            "2",
        ),
        ("Aria for Tenor and Orchestra in C major, K. 19c / KV 21: Allegro", "19c", ("21",), None),
        ("6 Minuets for Orchestra, K. 61h/deest: No. 4 in B-flat major", "61h", (), None),
        ('Divertimento no. 15 in B-flat major, K. 271H/K3 271b/287 "Lodron"', "271H", ("271b", "287"), None),
    ],
)
def test_musicbrainz_kochel_shapes(
    registry: Registry, title: str, number: str, alternates: tuple[str, ...], sub_number: str | None
) -> None:
    reference = registry.parse(title, "196")[0]
    assert (reference.number, reference.alternates, reference.sub_number) == (number, alternates, sub_number)


def test_deest_alone_is_not_a_reference(registry: Registry) -> None:
    assert registry.parse("2 Fugues in E-flat major, K. deest", "196") == []


def test_sloppy_numbers_do_not_collide(registry: Registry) -> None:
    k27 = registry.parse("Violin Sonata no. 12 in G major, K.27", "196")[0]
    anh = registry.parse("Fugue in C minor, K. Anh. H 12,12 / 626b", "196")[0]
    k42 = registry.parse("Grabmusik, K.42", "196")[0]
    fragment = registry.parse("Sonata Movement in C, K. 42 (Fr 1771a)", "196")[0]
    assert not k27.identifiers() & anh.identifiers()
    assert k42.identifiers() == fragment.identifiers() == {"42"}


def test_canonical_numbers() -> None:
    assert canonical_number("hoboken", "XI107") == canonical_number("hoboken", "XI:107") == "XI:107"
    assert canonical_number("opus", "posth.103") == "103"
    assert canonical_number("kochel", "Anh. C 17.04") == "anhc17.04"
    assert canonical_number("talbot", "So.1") == "So1"


def test_opus_and_kochel_letters_ignore_case() -> None:
    assert canonical_number("opus", "82A") == canonical_number("opus", "82a")
    assert canonical_number("kochel", "33B") == canonical_number("kochel", "33b")
    assert canonical_number("twv", "55:A4") != canonical_number("twv", "55:a4")
    assert canonical_number("hoboken", "IV:Es1") != canonical_number("hoboken", "IV:es1")
    assert canonical_number("deutsch", "936A") != canonical_number("deutsch", "936a")


def test_kochel_numbers_joined_by_plus(registry: Registry) -> None:
    reference = registry.parse("Symphony [no. 52] in C major, K. 208+102", "196")[0]
    assert (reference.number, reference.alternates) == ("208", ("102",))


def test_every_verified_system_names_a_source(registry: Registry) -> None:
    for system in registry.systems:
        assert not system.verified or (system.source and system.name)
