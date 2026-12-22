import Foundation

nonisolated struct SearchTerm: Equatable, Sendable {
    let alternatives: [String]
    let isExact: Bool
}

nonisolated enum SearchQuery {
    static let workWeights = [10.0, 10.0, 1.0]
    static let composerWeights = [10.0, 5.0, 1.0]
    static let numberLabels = ["no", "op"]
    static let plainWorkOrder = "(w.popular OR w.recommended) DESC, bm25(works_fts, ?, ?, ?), w.num"
    static let numberedWorkOrder = """
        w.num IN (SELECT rowid FROM works_fts WHERE works_fts MATCH ?) DESC, (w.popular OR w.recommended) DESC, \
        w.num IN (SELECT rowid FROM works_fts WHERE works_fts MATCH ?) DESC, w.form IS 'Symphony' DESC, \
        bm25(works_fts, ?, ?, ?), w.num
        """

    static func workOrder(_ terms: [SearchTerm]) -> (order: String, ranking: [String]) {
        guard let numbered = numberExpression(terms, labels: numberLabels),
            let titled = numberExpression(terms, labels: Array(numberLabels.prefix(1)))
        else { return (plainWorkOrder, []) }
        return (numberedWorkOrder, [numbered, titled])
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
