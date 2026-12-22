import Foundation

nonisolated struct SearchTerm: Equatable, Sendable {
    let alternatives: [String]
    let isExact: Bool
}

nonisolated struct ComposerForms: Equatable, Sendable {
    let id: String
    let forms: Set<String>
    let priority: Int
    let num: Int
}

nonisolated enum SearchQuery {
    static let workWeights = [10.0, 10.0, 1.0]
    static let composerWeights = [10.0, 5.0, 1.0]
    static let numberLabels = ["no", "op"]
    static let inWorks = "w.num IN (SELECT rowid FROM works_fts WHERE works_fts MATCH ?) DESC"
    static let byComposer = """
        w.composer_id IN (SELECT named.id FROM composers_fts JOIN composers AS named \
        ON named.num = composers_fts.rowid WHERE composers_fts MATCH ?) DESC
        """
    static let popular = "(w.popular OR w.recommended) DESC"
    static let symphony = "w.form IS 'Symphony' DESC"
    static let relevance = "found.score, w.num"
    static let workMatches = """
        WITH hit AS MATERIALIZED (SELECT rowid AS num, bm25(works_fts, ?, ?, ?) AS score FROM works_fts \
        WHERE works_fts MATCH ?), part AS MATERIALIZED (SELECT rowid AS num, bm25(movements_fts) AS score \
        FROM movements_fts WHERE movements_fts MATCH ? AND rowid NOT IN (SELECT num FROM hit)), \
        found AS (SELECT num, score, 0 AS partial FROM hit UNION ALL SELECT num, score, 1 FROM part)
        """

    static func workOrder(_ terms: [SearchTerm]) -> (order: String, ranking: [String]) {
        let numbered = numberExpression(terms, labels: numberLabels)
        let titled = numberExpression(terms, labels: Array(numberLabels.prefix(1)))
        var keys: [(String, String?)] = [("found.partial", nil)]
        if let numbered {
            keys.append((inWorks, numbered))
        }
        keys += [(byComposer, composerNamesExpression(terms)), (popular, nil), (inWorks, wholeWordsExpression(terms))]
        if let titled {
            keys += [(inWorks, titled), (symphony, nil)]
        }
        keys.append((relevance, nil))
        return (keys.map(\.0).joined(separator: ", "), keys.compactMap(\.1))
    }

    static func wholeWordsExpression(_ terms: [SearchTerm]) -> String {
        terms.map { match($0, isLast: false) }.joined(separator: " AND ")
    }

    static func composerNamesExpression(_ terms: [SearchTerm]) -> String {
        terms.flatMap(\.alternatives).map { "\"\($0)\"" }.joined(separator: " OR ")
    }

    static func allowedEdits(_ word: String) -> Int {
        let length = word.unicodeScalars.count
        return length < 4 ? 0 : length < 8 ? 1 : 2
    }

    static func editDistance(_ left: String, _ right: String) -> Int {
        let other = Array(right.unicodeScalars)
        var previous = Array(0...other.count)
        for (row, letter) in left.unicodeScalars.enumerated() {
            var current = [row + 1]
            for (column, scalar) in other.enumerated() {
                current.append(
                    min(previous[column + 1] + 1, current[column] + 1, previous[column] + (letter == scalar ? 0 : 1)))
            }
            previous = current
        }
        return previous[other.count]
    }

    static func composerForms(_ names: [String?]) -> Set<String> {
        Set(names.compactMap(\.self).flatMap { fold($0).split(separator: " ").map(String.init) })
    }

    static func closestComposers(words: [String], candidates: [ComposerForms]) -> [String] {
        guard !words.isEmpty else { return [] }
        let scored: [(distance: Int, candidate: ComposerForms)] = candidates.compactMap { candidate in
            var total = 0
            for word in words {
                let best = candidate.forms.map { editDistance(word, $0) }.min() ?? word.unicodeScalars.count
                guard best <= allowedEdits(word) else { return nil }
                total += best
            }
            return (total, candidate)
        }
        return
            scored.sorted {
                ($0.distance, -$0.candidate.priority, $0.candidate.num)
                    < ($1.distance, -$1.candidate.priority, $1.candidate.num)
            }
            .map(\.candidate.id)
    }

    static func fold(_ value: String) -> String {
        let decomposed = value.folding(options: .caseInsensitive, locale: nil).decomposedStringWithCompatibilityMapping
        var folded = String.UnicodeScalarView()
        for scalar in decomposed.unicodeScalars where scalar.properties.canonicalCombiningClass == .notReordered {
            folded.append(isWordScalar(scalar) ? scalar : " ")
        }
        return String(folded).folding(options: .caseInsensitive, locale: nil).split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    static func squash(_ value: String) -> String {
        fold(value).filter { !$0.isWhitespace }
    }

    static func terms(_ text: String, prefixes: [String: [String]], stopWords: Set<String>) -> [SearchTerm] {
        let tokens = fold(text).split(separator: " ").flatMap { splitGlued(String($0), prefixes: prefixes) }
        var terms: [SearchTerm] = []
        var index = 0
        while index < tokens.count {
            let token = tokens[index]
            let following = index + 1 < tokens.count ? tokens[index + 1] : ""
            if let canonicals = prefixes[token], startsWithDigit(following) {
                let glued = canonicals.map { $0 + following }
                terms.append(SearchTerm(alternatives: glued + ["\(token) \(following)"], isExact: true))
                index += 2
                continue
            }
            if !stopWords.contains(token) {
                terms.append(SearchTerm(alternatives: [token], isExact: false))
            }
            index += 1
        }
        return terms
    }

    static func expression(_ terms: [SearchTerm]) -> String {
        terms.enumerated().map { index, term in match(term, isLast: index == terms.count - 1) }
            .joined(separator: " AND ")
    }

    static func numberExpression(_ terms: [SearchTerm], labels: [String]) -> String? {
        guard terms.contains(where: isNumber) else { return nil }
        return terms.enumerated().map { index, term in
            guard isNumber(term) else { return match(term, isLast: index == terms.count - 1) }
            let phrases = labels.map { "\"\($0) \(term.alternatives[0])\"" }
            return "{title} : (\(phrases.joined(separator: " OR ")))"
        }
        .joined(separator: " AND ")
    }

    private static func match(_ term: SearchTerm, isLast: Bool) -> String {
        let wildcard = isLast && !term.isExact ? "*" : ""
        let quoted = term.alternatives.map { "\"\($0)\"\(wildcard)" }
        return quoted.count == 1 ? quoted[0] : "(\(quoted.joined(separator: " OR ")))"
    }

    private static func isNumber(_ term: SearchTerm) -> Bool {
        !term.isExact && term.alternatives.count == 1 && !term.alternatives[0].isEmpty
            && term.alternatives[0].unicodeScalars.allSatisfy { ("0"..."9").contains($0) }
    }

    private static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: true
        case .decimalNumber, .letterNumber, .otherNumber: true
        default: scalar == "_"
        }
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.numericType == .decimal || scalar.properties.numericType == .digit
    }

    private static func startsWithDigit(_ token: String) -> Bool {
        token.unicodeScalars.first.map(isDigit) ?? false
    }

    private static func splitGlued(_ token: String, prefixes: [String: [String]]) -> [String] {
        let scalars = token.unicodeScalars
        let letters = scalars.prefix { ("a"..."z").contains($0) }
        let rest = scalars.dropFirst(letters.count)
        guard !letters.isEmpty, let first = rest.first, first.properties.numericType == .decimal,
            rest.dropFirst().allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) }),
            prefixes[String(letters)] != nil
        else { return [token] }
        return [String(letters), String(rest)]
    }
}
