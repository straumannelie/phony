import Foundation

nonisolated struct MovementTitle: Equatable, Sendable {
    let numeral: String?
    let text: String

    init(numeral: String?, text: String) {
        self.numeral = numeral
        self.text = text
    }

    init(_ title: String) {
        if let match = title.wholeMatch(of: /([IVXLC]+)\.\s+(\S.*)/) {
            self.init(numeral: String(match.1), text: String(match.2))
        } else {
            self.init(numeral: nil, text: title)
        }
    }
}
