import Foundation

nonisolated enum CatalogueStatus: String, CaseIterable, Hashable, Sendable {
    case all = "All"
    case discovered = "Discovered"
    case undiscovered = "Undiscovered"
}

nonisolated enum CatalogueOrder: String, CaseIterable, Hashable, Sendable {
    case byComposer = "By Composer"
    case byTitle = "By Title"
}

nonisolated struct WorkGroup: Equatable, Sendable {
    let composerID: String
    let composerName: String
    let works: [WorkSummary]
}

nonisolated enum CatalogueResults {
    static func filter(
        _ works: [WorkSummary], status: CatalogueStatus, discovered: Set<String>
    ) -> [WorkSummary] {
        switch status {
        case .all: works
        case .discovered: works.filter { discovered.contains($0.id) }
        case .undiscovered: works.filter { !discovered.contains($0.id) }
        }
    }

    static func byComposer(_ works: [WorkSummary], isRanked: Bool) -> [WorkGroup] {
        var order: [String] = []
        var grouped: [String: [WorkSummary]] = [:]
        for work in works {
            if grouped[work.composerID] == nil {
                order.append(work.composerID)
            }
            grouped[work.composerID, default: []].append(work)
        }
        let groups = order.compactMap { id in
            grouped[id].map { works in
                WorkGroup(
                    composerID: id,
                    composerName: works[0].composerFullName,
                    works: isRanked ? works : ComposerWorks.alphabetical(works)
                )
            }
        }
        guard !isRanked else { return groups }
        let names = Dictionary(works.map { ($0.composerID, $0.composerName) }) { first, _ in first }
        return groups.sorted { left, right in
            switch (names[left.composerID] ?? "").localizedStandardCompare(names[right.composerID] ?? "") {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: left.composerID < right.composerID
            }
        }
    }

    static func byTitle(_ works: [WorkSummary]) -> [WorkSummary] {
        ComposerWorks.alphabetical(works)
    }
}

nonisolated enum CatalogueTitle {
    static let fallback = "Catalogue"

    private static let uncountable: Set<String> = ["Incidental music", "Stabat Mater", "Te Deum", "Vespers"]
    private static let irregular = [
        "Concerto grosso": "Concerti grossi",
        "Prelude and fugue": "Preludes and fugues",
        "Sinfonia concertante": "Sinfonie concertanti",
        "Song without words": "Songs without words",
    ]
    private static let lowercaseWords: Set<String> = ["and", "without", "da", "de", "di", "for", "of", "the"]

    static func plural(_ form: String) -> String? {
        if uncountable.contains(form) {
            return nil
        }
        if let plural = irregular[form] {
            return plural
        }
        let lowered = form.lowercased()
        if lowered.hasSuffix("y"), let before = lowered.dropLast().last, !"aeiou".contains(before) {
            return String(form.dropLast()) + "ies"
        }
        if ["s", "sh", "ch", "x", "z"].contains(where: lowered.hasSuffix) {
            return form + "es"
        }
        return form + "s"
    }

    static func titleCase(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).enumerated().map { index, word in
            let word = String(word)
            guard index > 0, lowercaseWords.contains(word.lowercased()) || word.hasPrefix("d’") || word.hasPrefix("d'")
            else {
                return word.prefix(1).uppercased() + word.dropFirst()
            }
            return word
        }
        .joined(separator: " ")
    }

    static func natural(_ filter: CatalogueFilter) -> String? {
        let forms = filter.values(of: .form)
        let instruments = filter.values(of: .instrument)
        let eras = filter.values(of: .era)
        guard filter.trimmedQuery == nil, filter.values(of: .genre).isEmpty, filter.values(of: .composer).isEmpty,
            forms.count == 1, instruments.count <= 1, eras.count <= 1, let form = forms.first,
            let plural = plural(form)
        else { return nil }
        return [eras.first, instruments.first, plural].compactMap(\.self).map(titleCase).joined(separator: " ")
    }

    static func criteria(_ filter: CatalogueFilter, composerNames: [String: String]) -> [String] {
        var criteria: [String] = []
        if let query = filter.trimmedQuery {
            criteria.append("“\(query)”")
        }
        for family in filter.activeFamilies {
            let values = filter.values(of: family)
            let labels =
                family == .composer
                ? values.map { composerNames[$0] ?? $0 }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                : values.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            criteria.append(labels.joined(separator: ", "))
        }
        return criteria
    }

    static func examples(_ options: [FilterOption], family: FilterFamily, composerNames: [String: String])
        -> String
    {
        let frequent = options.sorted { ($0.count, $1.label) > ($1.count, $0.label) }.prefix(3)
        guard family != .era else {
            return options.filter { frequent.contains($0) }.map(\.label).joined(separator: ", ")
        }
        return frequent.map { family == .composer ? composerNames[$0.value] ?? $0.label : $0.label }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .joined(separator: ", ")
    }
}
