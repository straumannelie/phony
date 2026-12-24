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
    var discoveredAt: Date?
    var masterpieceAt: Date?
    var toListenAddedAt: Date?

    func effectiveDiscoveredAt(in timeZone: TimeZone) -> Date? {
        guard isDiscovered else { return nil }
        return discoveredAt ?? discoveryDay?.date(in: timeZone) ?? createdAt
    }

    var effectiveMasterpieceAt: Date? {
        isDiscovered && rating == .masterpiece ? masterpieceAt ?? createdAt : nil
    }

    var effectiveToListenAddedAt: Date? {
        isToListen ? toListenAddedAt ?? createdAt : nil
    }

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
        kept.modifiedAt = latest.modifiedAt
        kept.isDiscovered = records.contains(where: \.isDiscovered)
        kept.discoveryDay = records.compactMap(\.discoveryDay).min()
        let rated = byRecency.first { $0.rating != nil }
        kept.rating = rated?.rating
        kept.masterpieceAt = kept.rating == .masterpiece ? rated?.masterpieceAt : nil
        kept.note = joined(byRecency.map(\.note))
        kept.heardLive = records.contains(where: \.heardLive)
        kept.isToListen = records.contains(where: \.isToListen)
        kept.discoveredAt = earliest(records.filter(\.isDiscovered).map(\.discoveredAt))
        kept.toListenAddedAt = earliest(records.filter(\.isToListen).map(\.toListenAddedAt))
        kept.favouriteMovements = byCreation.map(\.favouriteMovements).reduce([], union)
        return MergedWorkRecords(kept: kept, deletedRecordIDs: byCreation.dropFirst().map(\.recordID))
    }

    private static func earliest(_ dates: [Date?]) -> Date? {
        dates.contains(nil) ? nil : dates.compactMap(\.self).min()
    }

    static func joined(_ notes: [String?]) -> String? {
        var seen: Set<String> = []
        let distinct = notes.compactMap(\.self).filter { seen.insert($0).inserted }
        return distinct.isEmpty ? nil : distinct.joined(separator: "\n\n")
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

nonisolated struct TopComposersDraft: Equatable, Sendable {
    var composers: [Composer] = []
    private(set) var storedIDs: [String] = []

    mutating func receive(storedIDs ids: [String], composers stored: [Composer]) {
        guard ids != storedIDs else { return }
        storedIDs = ids
        composers = stored
    }
}

nonisolated struct ProfileValues: Equatable, Sendable {
    static let neverModified = Date(timeIntervalSince1970: -2_208_988_800)

    var recordID: String
    var createdAt: Date
    var givenName: String?
    var onboardedAt: Date?
    var modifiedAt = Self.neverModified
}

nonisolated enum ProfileMerge {
    static func merge(_ profiles: [ProfileValues]) -> ProfileValues? {
        let latest = profiles.max {
            ($0.modifiedAt, $0.givenName ?? "") < ($1.modifiedAt, $1.givenName ?? "")
        }
        let oldest = profiles.min { ($0.createdAt, $0.recordID) < ($1.createdAt, $1.recordID) }
        guard var merged = latest, let oldest else { return nil }
        merged.recordID = oldest.recordID
        merged.createdAt = oldest.createdAt
        merged.onboardedAt = profiles.compactMap(\.onboardedAt).min()
        return merged
    }
}
