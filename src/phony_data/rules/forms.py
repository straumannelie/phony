import re

FORMS: tuple[tuple[str, str], ...] = (
    ("Sinfonia concertante", r"sinfonia\s+concertante|symphoni[ey]\s+concertante"),
    ("Concerto grosso", r"concert[oi]\s+gross[oi]"),
    ("Song without words", r"songs?\s+without\s+words|lieder\s+ohne\s+worte|romances?\s+sans\s+paroles"),
    ("Trio sonata", r"trio\s+sonatas?|sonate?\s+a\s+tre"),
    ("Chorale prelude", r"chorale\s+preludes?|choralvorspiel(?:e)?"),
    ("Prelude and fugue", r"preludes?\s+and\s+fugues?|prelude\s+et\s+fugue|praeludium\s+und\s+fuge"),
    ("Incidental music", r"incidental\s+music|buhnenmusik"),
    ("Symphonic poem", r"symphonic\s+poems?|tone\s+poems?|poemes?\s+symphoniques?|sinfonische\s+dichtung"),
    ("Te Deum", r"te\s+deum"),
    ("Fugue", r"magnificat\s+fugues?"),
    ("Stabat Mater", r"stabat\s+mater"),
    ("Cadenza", r"cadenz(?:a|as|e)|kadenz(?:en)?"),
    ("Concertino", r"concertin[oi]"),
    ("Sonatina", r"sonatin[ae]|sonatines?"),
    ("Concerto", r"concertos?|concerti|konzert"),
    ("Sinfonia", r"sinfonia"),
    ("Symphony", r"symphon(?:y|ies|ie|ien)|sinfonie"),
    ("Sonata", r"sonat(?:a|as|e|es|en)"),
    ("Quartet", r"quartets?|quartett[eoi]?|quatuors?"),
    ("Quintet", r"quintets?|quintett[eoi]?|quintettes?"),
    ("Sextet", r"sextets?|sextuors?|sextettes?"),
    ("Septet", r"septets?|septuors?"),
    ("Octet", r"octets?|octuors?"),
    ("Nonet", r"nonets?"),
    ("Trio", r"trios?"),
    ("Duo", r"duos?|duets?|duetti|duetto"),
    ("Suite", r"suites?"),
    ("Partita", r"partitas?|partite"),
    ("Overture", r"overtures?|ouvertures?"),
    ("Opera", r"operas?|singspiel"),
    ("Operetta", r"operettas?|operette"),
    ("Ballet", r"ballets?"),
    ("Requiem", r"requiems?"),
    ("Mass", r"mass(?:es)?|missa|messe[n]?"),
    ("Oratorio", r"oratorios?"),
    (
        "Passion",
        r"passio|(?:st\.?|saint|sankt)\s+\w+\s+passion|(?:matthew|john|luke|mark|matthaus|johannes|lukas|markus)\s+passion"
        r"|passion\s+(?:according|nach|cantata|oratorio)|passionsmusik|passions?(?=\s*(?:$|[\"'”),]))",
    ),
    ("Cantata", r"cantatas?|kantaten?"),
    ("Magnificat", r"magnificat"),
    ("Vespers", r"vespers|vesperae|vespro"),
    ("Psalm", r"psalms?|psalmus|salmo|psaume"),
    ("Motet", r"motets?|motetten?"),
    ("Anthem", r"anthems?"),
    ("Hymn", r"hymns?|hymnus"),
    ("Madrigal", r"madrigals?|madrigali|madrigale"),
    ("Chorale", r"chorales?"),
    ("Aria", r"arias?|arien"),
    ("Song", r"songs?|lied(?:er)?|chansons?"),
    ("Prelude", r"preludes?|praeludium|preludio"),
    ("Fugue", r"fugues?|fug[ae]"),
    (
        "Invention",
        r"^inventions?|(?:two|three|2|3)[- ]part\s+inventions?|inventions?(?=\s+(?:no\b|in\b|[ivx]+\b|\d))|inventio",
    ),
    ("Toccata", r"toccatas?|toccate"),
    ("Ricercar", r"ricercar[ei]?|ricercata"),
    ("Canzona", r"canzonas?|canzone|canzoni"),
    ("Canon", r"canons?"),
    ("Variation", r"variations?|variationen|variazioni"),
    ("Etude", r"etudes?|studies"),
    ("Nocturne", r"nocturnes?|notturn[oi]"),
    ("Impromptu", r"impromptus?"),
    ("Ballade", r"ballades?"),
    ("Scherzo", r"scherz(?:o|i|os)"),
    ("Rhapsody", r"rhapsod(?:y|ies|ie|ien)|rapsodi[ae]"),
    ("Bagatelle", r"bagatelles?|bagatellen"),
    ("Intermezzo", r"intermezz[oi]"),
    ("Barcarolle", r"barcarolles?|barcarola"),
    ("Berceuse", r"berceuses?"),
    ("Lullaby", r"lullab(?:y|ies)|wiegenlied(?:er)?"),
    ("Humoresque", r"humoresques?|humoreske"),
    ("Romance", r"romances?|romanzen?|romanza"),
    ("Elegy", r"elegy|elegies|elegie|elegia"),
    ("Caprice", r"caprices?|capriccios?|capricci"),
    ("Fantasia", r"fantasias?|fantasies?|fantaisies?|fantasy|phantasy|fantasie"),
    ("Rondo", r"rondos?"),
    ("Serenade", r"serenades?|serenata"),
    ("Divertimento", r"divertiment[oi]"),
    ("Cassation", r"cassations?|cassazione"),
    ("Passacaglia", r"passacagli[ae]|passacailles?"),
    ("Chaconne", r"chaconnes?|ciaccona"),
    ("Fanfare", r"fanfares?"),
    ("March", r"march(?:es)?|marchas?|marsch|marcia"),
    ("Polonaise", r"polonaises?"),
    ("Mazurka", r"mazurkas?"),
    ("Waltz", r"waltz(?:es)?|valses?|walzer"),
    ("Polka", r"polkas?"),
    ("Quadrille", r"quadrilles?"),
    ("Galop", r"galops?"),
    ("Minuet", r"minuets?|menuets?|menuett[eo]?"),
    ("Galliard", r"galliards?|gagliarda|gaillarde"),
    ("Pavane", r"pavans?|pavanes?|pavana|paven"),
    ("Tango", r"tangos?"),
    ("Dance", r"dances?|danzas?|danses?|tanz|tanze"),
)

FORM_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = tuple(
    (name, re.compile(r"\b(?:" + pattern + r")\b")) for name, pattern in FORMS
)

NUMBERED_FORMS = (
    r"concerto|concertino|symphony|sinfonia|sonata|sonatina|quartet|quintet|sextet|septet|octet"
    r"|trio|suite|partita|mass|cantata|serenade|divertimento|cassation|overture|ballade|scherzo"
    r"|nocturne|impromptu|rhapsody|etude|waltz|mazurka|polonaise|prelude|fugue|invention|fantasia"
    r"|canzona|ricercar|toccata|bagatelle|intermezzo|romance|caprice|hungarian rhapsody|psalm"
)
_WORK_NUMBER = re.compile(rf"\b(?:{NUMBERED_FORMS})\s+no\.?\s*(\d+[a-z]?)\b", re.IGNORECASE)


_DESCRIPTOR_FOLLOWERS = r"(?=\s+(?:for|from)\b|\s*(?:\(|$))"
_DESCRIPTOR_OVERRIDES = {"Passion": r"passions?|passio", "Invention": r"inventions?"}
DESCRIPTOR_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = tuple(
    (
        name,
        re.compile(
            r",\s*(?:an?\s+|the\s+)?(?:" + _DESCRIPTOR_OVERRIDES.get(name, pattern) + r")\b" + _DESCRIPTOR_FOLLOWERS
        ),
    )
    for name, pattern in FORMS
)


def classify_form(*texts: str) -> str | None:
    for text in texts:
        described = [
            (match.start(), index, name)
            for index, (name, pattern) in enumerate(DESCRIPTOR_PATTERNS)
            if (match := pattern.search(text))
        ]
        if described:
            return min(described)[2]
        matches = [
            (match.start(), index, name)
            for index, (name, pattern) in enumerate(FORM_PATTERNS)
            if (match := pattern.search(text))
        ]
        if matches:
            return min(matches)[2]
    return None


def work_number(title: str) -> str | None:
    match = _WORK_NUMBER.search(title)
    return match.group(1) if match else None
