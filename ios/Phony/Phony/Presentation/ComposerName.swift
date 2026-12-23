import Foundation

nonisolated struct ComposerName: Equatable, Sendable {
    let given: String?
    let family: String

    init(given: String?, family: String) {
        self.given = given
        self.family = family
    }

    init(complete: String, short: String) {
        let given = complete.hasSuffix(short) ? String(complete.dropLast(short.count)) : ""
        let trimmed = given.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty, given.last == " " {
            self.init(given: trimmed, family: short)
        } else {
            self.init(given: nil, family: complete)
        }
    }

    init(_ composer: Composer) {
        self.init(complete: composer.completeName, short: composer.name)
    }
}

nonisolated enum Eras {
    static func ordered(_ composers: [Composer]) -> [String] {
        let earliest = Dictionary(grouping: composers.filter { $0.epoch != nil }, by: { $0.epoch ?? "" })
            .mapValues { group in group.compactMap(\.birthYear).min() ?? Int.max }
        return earliest.keys.sorted { (earliest[$0] ?? .max, $0) < (earliest[$1] ?? .max, $1) }
    }
}

nonisolated enum ExternalSearch {
    static func query(composer: String, title: String) -> String {
        "\(composer) \(WorkTitle.capitalisingNumbers(title))"
    }

    static func spotify(composer: String, title: String) -> URL? {
        let text = query(composer: composer, title: title)
        guard let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(["/"]))
        else { return nil }
        return URL(string: "https://open.spotify.com/search/\(encoded)")
    }

    static func youtube(composer: String, title: String) -> URL? {
        var components = URLComponents(string: "https://www.youtube.com/results")
        components?.queryItems = [URLQueryItem(name: "search_query", value: query(composer: composer, title: title))]
        return components?.url
    }
}
