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
        } else if let match = title.wholeMatch(of: /(\d{1,4})\.\s+(\S.*)/),
            let number = Int(match.1), let numeral = Self.roman(number)
        {
            self.init(numeral: numeral, text: String(match.2))
        } else {
            self.init(numeral: nil, text: title)
        }
    }

    static func roman(_ number: Int) -> String? {
        guard (1...3999).contains(number) else { return nil }
        let symbols: [(Int, String)] = [
            (1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"), (50, "L"), (40, "XL"),
            (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I"),
        ]
        var remaining = number
        var result = ""
        for (value, symbol) in symbols {
            while remaining >= value {
                result += symbol
                remaining -= value
            }
        }
        return result
    }
}
