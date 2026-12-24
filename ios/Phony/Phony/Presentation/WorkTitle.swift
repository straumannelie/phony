import Foundation

nonisolated struct WorkTitle: Equatable, Sendable {
    let main: String
    let key: String?
    let reference: String?
    let nickname: String?

    init(main: String, key: String?, reference: String?, nickname: String? = nil) {
        self.main = main
        self.key = key
        self.reference = reference
        self.nickname = nickname
    }

    init(title: String, keyTonic: String?, keyMode: String?, references: [CatalogueReference]) {
        let key = keyTonic.map { tonic in keyMode.map { "\(tonic) \($0)" } ?? tonic }
        var parts = Parts(title, key: key, references: references)
        var nickname: String?
        if let named = Self.nickname(endOf: title) {
            let rest = Parts(named.rest, key: key, references: references)
            if rest.isSplit {
                parts = rest
                nickname = named.nickname
            }
        }
        let isKeyInTitle =
            Parts.spellings(of: key).contains { parts.main.contains(" in \($0)") }
            || keyMode == "major"
                && Parts.spellings(of: keyTonic).contains { Self.names(majorTonic: $0, in: parts.main) }
        let unmentioned = references.first.flatMap {
            title.localizedCaseInsensitiveContains($0.source) ? nil : $0.display
        }
        self.init(
            main: Self.capitalisingNumbers(Self.normalising(references, in: parts.main)),
            key: isKeyInTitle ? nil : key,
            reference: parts.references.isEmpty
                ? unmentioned : parts.references.map(\.display).joined(separator: ", "),
            nickname: nickname
        )
    }

    var quotedNickname: String? { nickname.map { "“\($0)”" } }

    static func nickname(endOf title: String) -> (rest: String, nickname: String)? {
        guard title.last == "\"" else { return nil }
        let body = title.dropLast()
        guard let opening = body.lastIndex(of: "\"") else { return nil }
        let nickname = body[body.index(after: opening)...]
        let rest = body[..<opening]
        guard !nickname.isEmpty, rest.hasSuffix(", "), rest.count > 2 else { return nil }
        return (String(rest.dropLast(2)), String(nickname))
    }

    static func names(majorTonic tonic: String, in title: String) -> Bool {
        guard let range = title.range(of: " in \(tonic)") else { return false }
        let rest = title[range.upperBound...].lowercased()
        let isWhole = rest.first.map { !$0.isLetter && !$0.isNumber && $0 != "-" } ?? true
        return isWhole && ![" flat", " sharp", " minor"].contains { rest.hasPrefix($0) }
    }

    static func normalising(_ references: [CatalogueReference], in text: String) -> String {
        var result = text
        for reference in references where reference.source != reference.display {
            guard let range = result.range(of: reference.source), isWhole(range, in: result) else { continue }
            result.replaceSubrange(range, with: reference.display)
        }
        return result
    }

    private static func isWhole(_ range: Range<String.Index>, in text: String) -> Bool {
        let isBoundary: (Character) -> Bool = { " ,;()".contains($0) }
        let before = range.lowerBound == text.startIndex || isBoundary(text[text.index(before: range.lowerBound)])
        let after = range.upperBound == text.endIndex || isBoundary(text[range.upperBound])
        return before && after
    }

    static func capitalisingNumbers(_ text: String) -> String {
        guard text.contains("op.") || text.contains("no.") else { return text }
        var result = ""
        var previous: Character?
        var index = text.startIndex
        while index < text.endIndex {
            let isAtBoundary = previous.map { !($0.isLetter || $0.isNumber || $0 == "_") } ?? true
            let rest = text[index...]
            if isAtBoundary, let word = ["op.", "no."].first(where: { rest.hasPrefix($0) }) {
                result += word.prefix(1).uppercased() + word.dropFirst()
                index = text.index(index, offsetBy: word.count)
                previous = "."
                continue
            }
            result.append(text[index])
            previous = text[index]
            index = text.index(after: index)
        }
        return result
    }
}

nonisolated private struct Parts {
    var main: String
    var references: [CatalogueReference] = []
    var hasKey = false

    var isSplit: Bool { hasKey || !references.isEmpty }

    init(_ text: String, key: String?, references known: [CatalogueReference]) {
        main = text
        var remaining = known.sorted { $0.source.count > $1.source.count }
        while let index = remaining.firstIndex(where: { main.hasSuffix(", \($0.source)") }) {
            let reference = remaining.remove(at: index)
            main.removeLast(reference.source.count + 2)
            references.insert(reference, at: 0)
        }
        if let spelling = Self.spellings(of: key).first(where: { main.hasSuffix(" in \($0)") }) {
            main.removeLast(spelling.count + 4)
            hasKey = true
        }
    }

    static func spellings(of key: String?) -> [String] {
        guard let key else { return [] }
        return key.contains("-") ? [key, key.replacing("-", with: " ")] : [key]
    }
}
