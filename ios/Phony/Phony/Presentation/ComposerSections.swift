import Foundation

nonisolated struct ComposerSection: Equatable, Sendable {
    let title: String
    let composers: [Composer]
}

nonisolated enum ComposerSections {
    static let main = "Main Composers"
    static let more = "More Composers"

    static func sections(all: [Composer], found: [Composer]?, era: String?) -> [ComposerSection] {
        let base: [Composer]
        if let found {
            let matches = Set(found.map(\.id))
            base = all.filter { matches.contains($0.id) }
        } else {
            base = all
        }
        let shown = base.filter { era == nil || $0.epoch == era }
        return [
            ComposerSection(title: main, composers: shown.filter(\.isPriority)),
            ComposerSection(title: more, composers: shown.filter { !$0.isPriority }),
        ]
        .filter { !$0.composers.isEmpty }
    }

    static func initial(of composer: Composer) -> String {
        let folded = composer.name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        return folded.first.map { String($0).uppercased() } ?? "#"
    }

    static func letters(in sections: [ComposerSection]) -> [String] {
        Set(sections.flatMap(\.composers).map(initial)).sorted()
    }

    static func target(for letter: String, in sections: [ComposerSection]) -> Composer? {
        sections.lazy.compactMap { $0.composers.first { initial(of: $0) == letter } }.first
    }
}
