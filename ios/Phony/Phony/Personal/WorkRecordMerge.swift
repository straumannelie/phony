import Foundation

nonisolated struct WorkRecordValues: Equatable, Sendable {
    var recordID: String
    var workID: String
    var createdAt: Date
    var modifiedAt: Date
    var isDiscovered = false
    var discoveryDay: LocalDay?
    var rating: Rating?
    var note: String?
    var heardLive = false
    var isToListen = false
    var favouriteMovements: [FavouriteMovement] = []

    var isBlank: Bool {
        !isDiscovered && !isToListen && !heardLive && discoveryDay == nil && rating == nil && note == nil
            && favouriteMovements.isEmpty
    }
}

nonisolated struct MergedWorkRecords: Equatable, Sendable {
    let kept: WorkRecordValues
    let deletedRecordIDs: [String]
}

nonisolated enum WorkRecordMerge {
    static func isOlder(_ left: WorkRecordValues, than right: WorkRecordValues) -> Bool {
        (left.createdAt, left.recordID) < (right.createdAt, right.recordID)
    }

    static func merge(_ records: [WorkRecordValues]) -> MergedWorkRecords? {
        let byCreation = records.sorted(by: isOlder)
        let byRecency = records.sorted { ($0.modifiedAt, $0.recordID) > ($1.modifiedAt, $1.recordID) }
        guard var kept = byCreation.first, let latest = byRecency.first else { return nil }
        var seenNotes: Set<String> = []
        let notes = byRecency.compactMap(\.note).filter { seenNotes.insert($0).inserted }
        kept.modifiedAt = latest.modifiedAt
        kept.isDiscovered = records.contains(where: \.isDiscovered)
        kept.discoveryDay = records.compactMap(\.discoveryDay).min()
        kept.rating = byRecency.compactMap(\.rating).first
        kept.note = notes.isEmpty ? nil : notes.joined(separator: "\n\n")
        kept.heardLive = records.contains(where: \.heardLive)
        kept.isToListen = records.contains(where: \.isToListen)
        kept.favouriteMovements = byCreation.map(\.favouriteMovements).reduce([], union)
        return MergedWorkRecords(kept: kept, deletedRecordIDs: byCreation.dropFirst().map(\.recordID))
    }

    static func union(_ first: [FavouriteMovement], _ second: [FavouriteMovement]) -> [FavouriteMovement] {
        var seen: Set<String> = []
        return (first + second).filter { seen.insert($0.identity).inserted }
    }
}

nonisolated struct TopComposerSlot: Equatable, Sendable {
    let composerID: String
    let position: Int
    let modifiedAt: Date
}

nonisolated enum TopComposers {
    static let limit = 4

    static func resolve(_ slots: [TopComposerSlot]) -> [String] {
        guard let latest = slots.map(\.modifiedAt).max() else { return [] }
        let ordered = slots.filter { $0.modifiedAt == latest }.sorted {
            ($0.position, $0.composerID) < ($1.position, $1.composerID)
        }
        return normalised(ordered.map(\.composerID))
    }

    static func normalised(_ composerIDs: [String]) -> [String] {
        var seen: Set<String> = []
        return Array(composerIDs.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(limit))
    }
}
