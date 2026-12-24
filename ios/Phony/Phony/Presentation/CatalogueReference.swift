import Foundation

nonisolated struct CatalogueReference: Hashable, Sendable {
    let source: String
    let display: String
}

nonisolated struct ReferenceFormatter: Sendable {
    let prefixes: Set<String>

    func reference(_ source: String, label: String) -> CatalogueReference {
        CatalogueReference(source: source, display: display(source, label: label))
    }

    func display(_ source: String, label: String) -> String {
        WorkTitle.capitalisingNumbers(spaced(source, label: label))
    }

    private func spaced(_ source: String, label: String) -> String {
        let letters = label.filter(\.isLetter)
        guard isKnown(letters), Self.isSame(source.prefix(letters.count), letters) else { return source }
        let number = source.dropFirst(letters.count).drop { $0 == "." || $0 == " " }
        guard !number.isEmpty else { return source }
        return "\(label) \(separatingInnerPrefix(number))"
    }

    private func separatingInnerPrefix(_ number: Substring) -> String {
        let letters = number.prefix(while: \.isLetter)
        let rest = number.dropFirst(letters.count)
        guard !letters.isEmpty, isKnown(letters), rest.first == ".", let next = rest.dropFirst().first, next != " "
        else { return String(number) }
        return "\(letters). \(rest.dropFirst())"
    }

    private func isKnown(_ letters: some StringProtocol) -> Bool {
        prefixes.contains(letters.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil))
    }

    private static func isSame(_ left: some StringProtocol, _ right: String) -> Bool {
        left.compare(right, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}
