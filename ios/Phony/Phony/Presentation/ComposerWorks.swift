import Foundation

nonisolated struct GenreCount: Equatable, Sendable {
    let genre: String
    let count: Int
}

nonisolated enum ComposerWorks {
    static func essential(_ works: [WorkSummary]) -> [WorkSummary] {
        works.filter { $0.isRecommended || $0.isPopular }
    }

    static func genres(_ works: [WorkSummary]) -> [GenreCount] {
        Dictionary(grouping: works, by: \.genre)
            .map { GenreCount(genre: $0.key, count: $0.value.count) }
            .sorted { $0.genre.localizedStandardCompare($1.genre) == .orderedAscending }
    }

    static func alphabetical(_ works: [WorkSummary]) -> [WorkSummary] {
        works.sorted { left, right in
            switch left.displayTitle.main.localizedStandardCompare(right.displayTitle.main) {
            case .orderedAscending: true
            case .orderedDescending: false
            case .orderedSame: left.id < right.id
            }
        }
    }

    static func discovered(
        _ records: [WorkRecordValues], among workIDs: Set<String>
    ) -> [WorkRecordValues] {
        Dictionary(grouping: records.filter { workIDs.contains($0.workID) }, by: \.workID).values
            .compactMap { WorkRecordMerge.merge($0)?.kept }
            .filter(\.isDiscovered)
    }
}

nonisolated struct DiscoveryYear: Equatable, Sendable {
    let year: Int?
    let discoveries: [WorkRecordValues]
}

nonisolated enum DiscoveriesByDate {
    static func sections(_ discoveries: [WorkRecordValues], timeZone: TimeZone) -> [DiscoveryYear] {
        let ordered = discoveries.sorted { left, right in
            switch (left.discoveryDay, right.discoveryDay) {
            case (let leftDay?, let rightDay?) where leftDay != rightDay: return leftDay > rightDay
            case (.some, nil): return true
            case (nil, .some): return false
            default:
                let leftDate = left.effectiveDiscoveredAt(in: timeZone) ?? .distantPast
                let rightDate = right.effectiveDiscoveredAt(in: timeZone) ?? .distantPast
                return leftDate == rightDate ? left.workID < right.workID : leftDate > rightDate
            }
        }
        var sections: [DiscoveryYear] = []
        for discovery in ordered {
            let year = discovery.discoveryDay.flatMap { Int($0.iso.prefix(4)) }
            if let last = sections.last, last.year == year {
                sections[sections.count - 1] = DiscoveryYear(year: year, discoveries: last.discoveries + [discovery])
            } else {
                sections.append(DiscoveryYear(year: year, discoveries: [discovery]))
            }
        }
        return sections
    }
}

extension WorkTitle {
    nonisolated var detail: String? {
        [key, reference].compactMap(\.self).joined(separator: ", ").nilIfEmpty
    }
}

extension Work {
    nonisolated var compositionYears: String? {
        let begin = compositionBegin.flatMap { Int($0.prefix(4)) }
        let end = compositionEnd.flatMap { Int($0.prefix(4)) }
        switch (begin, end) {
        case (let begin?, let end?): return begin == end ? String(begin) : "\(begin)–\(end)"
        case (let year?, nil), (nil, let year?): return String(year)
        case (nil, nil): return nil
        }
    }
}
