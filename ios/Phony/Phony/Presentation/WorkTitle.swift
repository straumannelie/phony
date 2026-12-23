import Foundation

nonisolated struct WorkTitle: Equatable, Sendable {
    let main: String
    let key: String?
    let reference: String?

    init(main: String, key: String?, reference: String?) {
        self.main = main
        self.key = key
        self.reference = reference
    }

    init(title: String, keyTonic: String?, keyMode: String?, references: [String]) {
        var remaining = title
        var splitReference: String?
        for reference in references where remaining.hasSuffix(", \(reference)") {
            remaining.removeLast(reference.count + 2)
            splitReference = reference
            break
        }
        let key = keyTonic.map { tonic in keyMode.map { "\(tonic) \($0)" } ?? tonic }
        var keyIsSeparate = false
        if let key {
            if remaining.hasSuffix(" in \(key)") {
                remaining.removeLast(key.count + 4)
                keyIsSeparate = true
            } else {
                keyIsSeparate = ![key, key.replacing("-", with: " ")].contains { title.contains(" in \($0)") }
            }
        }
        let reference =
            splitReference ?? references.first.flatMap { title.localizedCaseInsensitiveContains($0) ? nil : $0 }
        self.init(
            main: Self.capitalisingNumbers(remaining),
            key: keyIsSeparate ? key : nil,
            reference: reference.map(Self.capitalisingNumbers)
        )
    }

    static func capitalisingNumbers(_ text: String) -> String {
        text.replacing(/\bop\./, with: "Op.").replacing(/\bno\./, with: "No.")
    }
}
