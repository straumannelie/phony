import Foundation

nonisolated enum CatalogueError: Error, Equatable, CustomStringConvertible {
    case missingFromBundle
    case missingMeta(String)
    case unsupportedSchema(found: Int, supported: Int)

    var description: String {
        switch self {
        case .missingFromBundle: "The catalogue database is missing from the app bundle."
        case .missingMeta(let key): "The catalogue database has no \(key)."
        case .unsupportedSchema(let found, let supported):
            "The catalogue database has schema \(found); this build reads schema \(supported)."
        }
    }
}

final class Catalogue {
    static let supportedSchemaVersion = 2
    static let resourceName = "phony_catalogue"
    static let resourceExtension = "sqlite"

    private static let composerColumns = """
        c.id, c.name, c.complete_name, c.birth_year, c.death_year, c.epoch, c.nationality, c.portrait_url, \
        c.priority, c.works, c.biography_text, c.biography_source_url, c.biography_revision_url, \
        c.biography_attribution, c.biography_license, c.biography_license_url
        """
    private static let summaryColumns = """
        w.id, w.composer_id, c.name, w.title, w.subtitle, w.genre, w.popular, w.recommended, w.key_tonic, \
        w.key_mode, (SELECT group_concat(r.label || char(30) || r.display, char(31)) FROM work_catalogue_references AS r \
        WHERE r.work_id = w.id), c.complete_name
        """
    private static let summarySource = "works AS w JOIN composers AS c ON c.id = w.composer_id"

    let contentDigest: String
    let schemaVersion: Int

    private let database: SQLiteDatabase
    private let prefixes: [String: [String]]
    private let stopWords: Set<String>
    private let formatter: ReferenceFormatter

    init(url: URL) throws {
        let database = try SQLiteDatabase(readOnlyFileAt: url)
        let meta = try Dictionary(
            uniqueKeysWithValues: database.rows("SELECT key, value FROM meta") {
                ($0.requiredText(0), $0.requiredText(1))
            }
        )
        guard let version = meta["schema_version"].flatMap(Int.init) else {
            throw CatalogueError.missingMeta("schema_version")
        }
        guard version == Self.supportedSchemaVersion else {
            throw CatalogueError.unsupportedSchema(found: version, supported: Self.supportedSchemaVersion)
        }
        guard let digest = meta["content_digest"] else { throw CatalogueError.missingMeta("content_digest") }
        let pairs = try database.rows("SELECT prefix, canonical FROM catalogue_prefixes ORDER BY 1, 2") {
            ($0.requiredText(0), $0.requiredText(1))
        }
        self.database = database
        schemaVersion = version
        contentDigest = digest
        prefixes = Dictionary(grouping: pairs, by: \.0).mapValues { $0.map(\.1) }
        formatter = ReferenceFormatter(prefixes: Set(pairs.map(\.0)))
        stopWords = Set(try database.rows("SELECT word FROM search_stop_words") { $0.requiredText(0) })
    }

    static func bundled(in bundle: Bundle = .main) throws -> Catalogue {
        guard let url = bundle.url(forResource: resourceName, withExtension: resourceExtension) else {
            throw CatalogueError.missingFromBundle
        }
        return try Catalogue(url: url)
    }

    func composers() throws -> [Composer] {
        try database.rows(
            "SELECT \(Self.composerColumns) FROM composers AS c ORDER BY c.name COLLATE NOCASE, c.num",
            read: Self.composer
        )
    }

    func composer(id: String) throws -> Composer? {
        try database.rows(
            "SELECT \(Self.composerColumns) FROM composers AS c WHERE c.id = ?", [.text(id)], read: Self.composer
        ).first
    }

    func priorityComposerIDs() throws -> [String] {
        try database.rows("SELECT id FROM composers WHERE priority = 1 ORDER BY num") { $0.requiredText(0) }
    }

    func works(composerID: String) throws -> [WorkSummary] {
        try database.rows(
            """
            SELECT \(Self.summaryColumns) FROM \(Self.summarySource) \
            WHERE w.composer_id = ? AND w.redirect_to IS NULL \
            ORDER BY w.recommended DESC, w.popular DESC, w.title COLLATE NOCASE, w.num
            """,
            [.text(composerID)],
            read: summary
        )
    }

    func workIDs(composerID: String) throws -> [String] {
        try database.rows(
            "SELECT id FROM works WHERE composer_id = ? AND redirect_to IS NULL ORDER BY num", [.text(composerID)]
        ) { $0.requiredText(0) }
    }

    func essentialWorkIDs(composerID: String) throws -> Set<String> {
        Set(
            try database.rows(
                "SELECT id FROM works WHERE composer_id = ? AND redirect_to IS NULL AND (popular OR recommended)",
                [.text(composerID)]
            ) { $0.requiredText(0) })
    }

    func summary(id: String) throws -> WorkSummary? {
        try database.rows(
            "SELECT \(Self.summaryColumns) FROM \(Self.summarySource) WHERE w.id = ?", [.text(id)], read: summary
        ).first
    }

    func summaries(ids: Set<String>) throws -> [String: WorkSummary] {
        guard !ids.isEmpty else { return [:] }
        let found = try database.rows(
            """
            SELECT \(Self.summaryColumns) FROM \(Self.summarySource) \
            WHERE w.id IN (SELECT value FROM json_each(?))
            """,
            [.text(try Self.json(ids))],
            read: summary
        )
        return Dictionary(found.map { ($0.id, $0) }) { first, _ in first }
    }

    func statisticsFacts(ids: Set<String>) throws -> StatisticsFacts {
        let summaries = try summaries(ids: ids)
        let rows = try database.rows(
            """
            SELECT w.id, w.form, (SELECT group_concat(name, char(31)) FROM (SELECT DISTINCT s.name AS name \
            FROM work_solo_instruments AS s WHERE s.work_id = w.id)) FROM works AS w \
            WHERE w.id IN (SELECT value FROM json_each(?))
            """,
            [.text(try Self.json(ids))]
        ) { ($0.requiredText(0), $0.text(1), $0.text(2)?.split(separator: "\u{1F}").map(String.init) ?? []) }
        let works = rows.compactMap { id, form, soloists in
            summaries[id].map { (id, StatisticsWork(summary: $0, form: form, soloInstruments: soloists)) }
        }
        let essentials = try database.rows(
            """
            SELECT composer_id, count(*) FROM works WHERE redirect_to IS NULL AND (popular OR recommended) \
            GROUP BY composer_id
            """
        ) { ($0.requiredText(0), $0.integer(1) ?? 0) }
        let composers = try composers()
        return StatisticsFacts(
            works: Dictionary(works) { first, _ in first },
            composers: Dictionary(composers.map { ($0.id, $0) }) { first, _ in first },
            essentialCounts: Dictionary(essentials) { first, _ in first },
            eras: Eras.ordered(composers)
        )
    }

    func workIDs(matching text: String, among ids: Set<String>) throws -> Set<String> {
        let terms = SearchQuery.terms(text, prefixes: prefixes, stopWords: stopWords)
        guard !terms.isEmpty else { return ids }
        let isNamed = """
            (w.num IN (SELECT rowid FROM works_fts WHERE works_fts MATCH ?) OR w.composer_id IN \
            (SELECT named.id FROM composers_fts JOIN composers AS named ON named.num = composers_fts.rowid \
            WHERE composers_fts MATCH ?))
            """
        let parameters = terms.flatMap { term in
            let expression = SearchQuery.expression([term])
            return [SQLiteValue.text("{title catalogue_tokens} : \(expression)"), .text(expression)]
        }
        return Set(
            try database.rows(
                """
                SELECT w.id FROM works AS w WHERE w.id IN (SELECT value FROM json_each(?)) \
                AND \(Array(repeating: isNamed, count: terms.count).joined(separator: " AND "))
                """,
                [.text(try Self.json(ids))] + parameters
            ) { $0.requiredText(0) }
        )
    }

    private static func json(_ ids: Set<String>) throws -> String {
        String(decoding: try JSONEncoder().encode(ids.sorted()), as: UTF8.self)
    }

    func work(id: String) throws -> Work? {
        let instruments = try names("work_instruments", workID: id)
        let soloInstruments = try names("work_solo_instruments", workID: id)
        let movements = try movements(workID: id)
        return try database.rows(
            """
            SELECT \(Self.summaryColumns), w.redirect_to, w.form, w.composition_begin, w.composition_end, \
            w.musicbrainz_id FROM \(Self.summarySource) WHERE w.id = ?
            """,
            [.text(id)]
        ) { row in
            Work(
                summary: summary(row),
                redirectTo: row.text(12),
                form: row.text(13),
                compositionBegin: row.text(14),
                compositionEnd: row.text(15),
                musicbrainzID: row.text(16),
                instruments: instruments,
                soloInstruments: soloInstruments,
                movements: movements
            )
        }.first
    }

    func movements(workID: String) throws -> [Movement] {
        try database.rows(
            "SELECT list_order, title, kind, musicbrainz_id FROM movements WHERE work_id = ? ORDER BY list_order",
            [.text(workID)]
        ) { row in
            Movement(
                order: row.integer(0) ?? 0, title: row.requiredText(1), kind: row.text(2),
                musicbrainzID: row.requiredText(3)
            )
        }
    }

    func redirects() throws -> [String: String] {
        try Dictionary(
            uniqueKeysWithValues: database.rows("SELECT from_id, to_id FROM redirects") {
                ($0.requiredText(0), $0.requiredText(1))
            }
        )
    }

    func searchWorks(_ text: String, limit: Int = 20) throws -> [WorkSummary] {
        let terms = SearchQuery.terms(text, prefixes: prefixes, stopWords: stopWords)
        guard !terms.isEmpty else { return [] }
        let (order, ranking) = SearchQuery.workOrder(terms)
        let expression = SearchQuery.expression(terms)
        return try database.rows(
            """
            \(SearchQuery.workMatches) SELECT \(Self.summaryColumns) FROM found JOIN works AS w ON w.num = found.num \
            JOIN composers AS c ON c.id = w.composer_id ORDER BY \(order) LIMIT ?
            """,
            SearchQuery.workWeights.map(SQLiteValue.real) + [.text(expression), .text(expression)]
                + ranking.map(SQLiteValue.text) + [.integer(Int64(limit))],
            read: summary
        )
    }

    func catalogueWorks(_ filter: CatalogueFilter) throws -> [WorkSummary] {
        let (clauses, filterParameters) = filter.clauses()
        let conditions = (["w.redirect_to IS NULL"] + clauses).joined(separator: " AND ")
        guard let query = filter.trimmedQuery else {
            return try database.rows(
                "SELECT \(Self.summaryColumns) FROM \(Self.summarySource) WHERE \(conditions) ORDER BY w.num",
                filterParameters,
                read: summary
            )
        }
        let terms = SearchQuery.terms(query, prefixes: prefixes, stopWords: stopWords)
        guard !terms.isEmpty else { return [] }
        let (order, ranking) = SearchQuery.workOrder(terms)
        let expression = SearchQuery.expression(terms)
        return try database.rows(
            """
            \(SearchQuery.workMatches) SELECT \(Self.summaryColumns) FROM found JOIN works AS w ON w.num = found.num \
            JOIN composers AS c ON c.id = w.composer_id WHERE \(conditions) ORDER BY \(order)
            """,
            SearchQuery.workWeights.map(SQLiteValue.real) + [.text(expression), .text(expression)] + filterParameters
                + ranking.map(SQLiteValue.text),
            read: summary
        )
    }

    func filterOptions(_ family: FilterFamily) throws -> [FilterOption] {
        let option: (SQLiteRow) -> FilterOption = {
            FilterOption(value: $0.requiredText(0), label: $0.requiredText(1), count: $0.integer(2) ?? 0)
        }
        let alphabetical: ([FilterOption]) -> [FilterOption] = {
            $0.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
        }
        switch family {
        case .form, .genre:
            let column = family == .form ? "form" : "genre"
            return alphabetical(
                try database.rows(
                    """
                    SELECT \(column), \(column), count(*) FROM works \
                    WHERE redirect_to IS NULL AND \(column) IS NOT NULL GROUP BY \(column)
                    """,
                    read: option
                )
            )
        case .instrument:
            return alphabetical(
                try database.rows(
                    """
                    SELECT i.name, i.name, count(DISTINCT i.work_id) FROM (SELECT work_id, name FROM work_instruments \
                    UNION SELECT work_id, name FROM work_solo_instruments) AS i JOIN works AS w ON w.id = i.work_id \
                    WHERE w.redirect_to IS NULL GROUP BY i.name
                    """,
                    read: option
                )
            )
        case .era:
            let order = Eras.ordered(try composers())
            return try database.rows(
                """
                SELECT c.epoch, c.epoch, count(*) FROM works AS w JOIN composers AS c ON c.id = w.composer_id \
                WHERE w.redirect_to IS NULL AND c.epoch IS NOT NULL GROUP BY c.epoch
                """,
                read: option
            )
            .sorted { (order.firstIndex(of: $0.value) ?? .max) < (order.firstIndex(of: $1.value) ?? .max) }
        case .composer:
            return try database.rows(
                """
                SELECT c.id, c.complete_name, count(w.id) FROM composers AS c LEFT JOIN works AS w \
                ON w.composer_id = c.id AND w.redirect_to IS NULL GROUP BY c.id ORDER BY c.name COLLATE NOCASE, c.num
                """,
                read: option
            )
        }
    }

    func searchComposers(_ text: String, limit: Int = 20) throws -> [Composer] {
        let terms = SearchQuery.terms(text, prefixes: prefixes, stopWords: stopWords)
        guard !terms.isEmpty else { return [] }
        let found = try database.rows(
            """
            SELECT \(Self.composerColumns) FROM composers_fts JOIN composers AS c ON c.num = composers_fts.rowid \
            WHERE composers_fts MATCH ? ORDER BY c.priority DESC, bm25(composers_fts, ?, ?, ?), c.num LIMIT ?
            """,
            [.text(SearchQuery.expression(terms))] + SearchQuery.composerWeights.map(SQLiteValue.real)
                + [.integer(Int64(limit))],
            read: Self.composer
        )
        guard found.isEmpty else { return found }
        let candidates = try database.rows(
            "SELECT id, name, complete_name, name_variants, priority, num FROM composers"
        ) {
            ComposerForms(
                id: $0.requiredText(0), forms: SearchQuery.composerForms([$0.text(1), $0.text(2), $0.text(3)]),
                priority: $0.integer(4) ?? 0, num: $0.integer(5) ?? 0
            )
        }
        let words = terms.filter { !$0.isExact }.map { $0.alternatives[0] }
        let closest = SearchQuery.closestComposers(words: words, candidates: candidates).prefix(limit)
        let byID = Dictionary(uniqueKeysWithValues: try composers().map { ($0.id, $0) })
        return closest.compactMap { byID[$0] }
    }

    func searchExpression(_ text: String) -> String? {
        let terms = SearchQuery.terms(text, prefixes: prefixes, stopWords: stopWords)
        return terms.isEmpty ? nil : SearchQuery.expression(terms)
    }

    private func names(_ table: String, workID: String) throws -> [String] {
        try database.rows("SELECT name FROM \(table) WHERE work_id = ? ORDER BY list_order", [.text(workID)]) {
            $0.requiredText(0)
        }
    }

    private nonisolated static func composer(_ row: SQLiteRow) -> Composer {
        Composer(
            id: row.requiredText(0),
            name: row.requiredText(1),
            completeName: row.requiredText(2),
            birthYear: row.integer(3),
            deathYear: row.integer(4),
            epoch: row.text(5),
            nationality: row.text(6),
            portraitURL: row.text(7),
            isPriority: row.flag(8),
            workCount: row.integer(9) ?? 0,
            biography: row.text(10).map {
                Biography(
                    text: $0, sourceURL: row.text(11), revisionURL: row.text(12), attribution: row.text(13),
                    license: row.text(14), licenseURL: row.text(15)
                )
            }
        )
    }

    private func references(_ text: String?) -> [CatalogueReference] {
        (text?.split(separator: "\u{1F}") ?? []).compactMap { pair in
            let parts = pair.split(separator: "\u{1E}", maxSplits: 1)
            return parts.count == 2 ? formatter.reference(String(parts[1]), label: String(parts[0])) : nil
        }
    }

    private func summary(_ row: SQLiteRow) -> WorkSummary {
        WorkSummary(
            id: row.requiredText(0),
            composerID: row.requiredText(1),
            composerName: row.requiredText(2),
            title: row.requiredText(3),
            subtitle: row.text(4),
            genre: row.requiredText(5),
            isPopular: row.flag(6),
            isRecommended: row.flag(7),
            keyTonic: row.text(8),
            keyMode: row.text(9),
            references: references(row.text(10)),
            composerFullName: row.requiredText(11)
        )
    }
}
