import Foundation

nonisolated struct Credit: Identifiable, Hashable, Sendable {
    let name: String
    let detail: String
    let license: String
    let source: URL?
    let licenseURL: URL?

    var id: String { name }

    init(_ name: String, detail: String, license: String, source: String, licenseURL: String) {
        self.name = name
        self.detail = detail
        self.license = license
        self.source = URL(string: source)
        self.licenseURL = URL(string: licenseURL)
    }
}

nonisolated struct FontCredit: Identifiable, Hashable, Sendable {
    let name: String
    let use: String

    var id: String { name }
    var resource: String { "OFL-\(name.filter { $0 != " " })" }
}

nonisolated enum Credits {
    private static let publicDomain = "https://creativecommons.org/publicdomain/zero/1.0/"

    static let data = [
        Credit(
            "Open Opus", detail: "Composers, works and genres. Portraits are loaded from its site.",
            license: "Public domain (CC0 1.0)", source: "https://openopus.org", licenseURL: publicDomain),
        Credit(
            "MusicBrainz", detail: "Work identities, movements, catalogue numbers, composition dates and keys.",
            license: "CC0 1.0", source: "https://musicbrainz.org", licenseURL: publicDomain),
        Credit(
            "Wikidata", detail: "Composer identities, dates, nationalities and name variants.",
            license: "CC0 1.0", source: "https://www.wikidata.org", licenseURL: publicDomain),
        Credit(
            "Wikipedia",
            detail: "Composer biographies: the opening sentences of each English article, by its contributors. "
                + "Modified: punctuation left at the start of a parenthesis by a missing pronunciation is removed. "
                + "Every biography links to the version it comes from.",
            license: "CC BY-SA 4.0", source: "https://www.wikipedia.org",
            licenseURL: "https://creativecommons.org/licenses/by-sa/4.0/"),
    ]

    static let paintings = Credit(
        "Cleveland Museum of Art",
        detail: "The daily paintings, from its Open Access collection. Each painting’s sheet gives its full credit.",
        license: "CC0 1.0", source: "https://www.clevelandart.org/open-access", licenseURL: publicDomain)

    static let fonts = [
        FontCredit(name: "Lora", use: "Titles and text"),
        FontCredit(name: "Cormorant Garamond", use: "Library title and composer names"),
        FontCredit(name: "Inter", use: "Interface"),
        FontCredit(name: "Caveat", use: "Handwritten marks and numbers"),
        FontCredit(name: "Bravura", use: "The piano sign of the icon, drawn from this music font"),
    ]

    static func licenseText(of name: String) -> String? {
        fonts.first { $0.name == name }
            .flatMap { Bundle.main.url(forResource: $0.resource, withExtension: "txt") }
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            .map(reflowed)
    }

    static func reflowed(_ text: String) -> String {
        var paragraphs: [String] = []
        var continues = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = line.trimmingCharacters(in: .whitespaces)
            let isHeading = !line.contains(where: \.isLowercase)
            if line.isEmpty || line.allSatisfy({ $0 == "-" }) {
                continues = false
            } else if continues, let last = paragraphs.popLast() {
                paragraphs.append("\(last) \(line)")
            } else {
                paragraphs.append(line)
                continues = !isHeading
            }
        }
        return paragraphs.joined(separator: "\n\n")
    }
}

nonisolated enum AppVersion {
    static var label: String? {
        let info = Bundle.main.infoDictionary
        guard let version = info?["CFBundleShortVersionString"] as? String,
            let build = info?["CFBundleVersion"] as? String
        else { return nil }
        return "Version \(version) (\(build))"
    }
}
