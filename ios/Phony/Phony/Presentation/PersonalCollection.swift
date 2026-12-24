import Foundation

nonisolated enum PersonalCollection {
    static func merged(_ records: [WorkRecordValues]) -> [WorkRecordValues] {
        Dictionary(grouping: records, by: \.workID).values.compactMap { WorkRecordMerge.merge($0)?.kept }
    }

    static func discoveries(_ records: [WorkRecordValues]) -> [WorkRecordValues] {
        merged(records).filter(\.isDiscovered)
    }

    static func masterpieces(_ records: [WorkRecordValues]) -> [WorkRecordValues] {
        newestFirst(discoveries(records).filter { $0.rating == .masterpiece }, by: \.effectiveMasterpieceAt)
    }

    static func toListen(_ records: [WorkRecordValues]) -> [WorkRecordValues] {
        newestFirst(merged(records).filter(\.isToListen), by: \.effectiveToListenAddedAt)
    }

    static func newestFirst(
        _ records: [WorkRecordValues], by date: (WorkRecordValues) -> Date?
    ) -> [WorkRecordValues] {
        records.sorted { left, right in
            let leftDate = date(left) ?? .distantPast
            let rightDate = date(right) ?? .distantPast
            return leftDate == rightDate ? left.workID < right.workID : leftDate > rightDate
        }
    }
}

nonisolated enum ListOrder: String, CaseIterable, Hashable, Sendable {
    case dateAdded = "Date added"
    case composer = "Composer"
    case title = "Title"
}

nonisolated struct ListedWork: Equatable, Sendable, Identifiable {
    let values: WorkRecordValues
    let summary: WorkSummary

    var id: String { values.workID }
}

nonisolated struct ListedGroup: Equatable, Sendable, Identifiable {
    let composerID: String
    let name: ComposerName
    let works: [ListedWork]

    var id: String { composerID }
}

nonisolated enum WorkLists {
    static func listed(_ newestFirst: [WorkRecordValues], summaries: [String: WorkSummary]) -> [ListedWork] {
        newestFirst.compactMap { values in summaries[values.workID].map { ListedWork(values: values, summary: $0) } }
    }

    static func ordered(_ newestFirst: [ListedWork], by order: ListOrder) -> [ListedWork] {
        switch order {
        case .dateAdded: newestFirst
        case .composer: grouped(newestFirst).flatMap(\.works)
        case .title: alphabetical(newestFirst)
        }
    }

    static func grouped(_ works: [ListedWork]) -> [ListedGroup] {
        let byID = Dictionary(works.map { ($0.id, $0) }) { first, _ in first }
        return CatalogueResults.byComposer(works.map(\.summary), isRanked: false).map { group in
            ListedGroup(
                composerID: group.composerID,
                name: ComposerName(complete: group.composerName, short: group.works[0].composerName),
                works: group.works.compactMap { byID[$0.id] }
            )
        }
    }

    private static func alphabetical(_ works: [ListedWork]) -> [ListedWork] {
        let byID = Dictionary(works.map { ($0.id, $0) }) { first, _ in first }
        return ComposerWorks.alphabetical(works.map(\.summary)).compactMap { byID[$0.id] }
    }
}

nonisolated enum GivenName {
    static func possessive(_ name: String?) -> String? {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : "\(trimmed)’s"
    }
}
