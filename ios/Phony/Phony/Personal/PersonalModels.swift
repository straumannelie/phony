import Foundation
import SwiftData

nonisolated enum Rating: Int, CaseIterable, Codable, Sendable, Identifiable {
    case notForMe = 1
    case enjoyedIt = 2
    case lovedIt = 3
    case masterpiece = 4

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .notForMe: "Not for me"
        case .enjoyedIt: "Enjoyed it"
        case .lovedIt: "Loved it"
        case .masterpiece: "Masterpiece"
        }
    }
}

nonisolated struct FavouriteMovement: Codable, Hashable, Sendable {
    var musicbrainzID: String?
    var title: String

    enum CodingKeys: String, CodingKey {
        case musicbrainzID = "musicbrainz_id"
        case title
    }

    var identity: String {
        musicbrainzID.map { "musicbrainz:\($0)" } ?? "label:\(title)"
    }
}

@Model
final class WorkRecord {
    var recordID: String = ""
    var workID: String = ""
    var createdAt: Date = Date.distantPast
    var modifiedAt: Date = Date.distantPast
    var isDiscovered: Bool = false
    var discoveryDay: String?
    var rating: Int?
    var note: String?
    var heardLive: Bool = false
    var isToListen: Bool = false
    var favouriteMovementsData: Data?
    var discoveredAt: Date?
    var masterpieceAt: Date?
    var toListenAddedAt: Date?

    init(values: WorkRecordValues) {
        recordID = values.recordID
        apply(values)
    }

    var values: WorkRecordValues {
        WorkRecordValues(
            recordID: recordID,
            workID: workID,
            createdAt: createdAt,
            modifiedAt: modifiedAt,
            isDiscovered: isDiscovered,
            discoveryDay: discoveryDay.flatMap(LocalDay.init(iso:)),
            rating: rating.flatMap(Rating.init(rawValue:)),
            note: note,
            heardLive: heardLive,
            isToListen: isToListen,
            favouriteMovements: favouriteMovementsData.flatMap {
                try? JSONDecoder().decode([FavouriteMovement].self, from: $0)
            } ?? [],
            discoveredAt: discoveredAt,
            masterpieceAt: masterpieceAt,
            toListenAddedAt: toListenAddedAt
        )
    }

    func apply(_ values: WorkRecordValues) {
        workID = values.workID
        createdAt = values.createdAt
        modifiedAt = values.modifiedAt
        isDiscovered = values.isDiscovered
        discoveryDay = values.discoveryDay?.iso
        rating = values.rating?.rawValue
        note = values.note
        heardLive = values.heardLive
        isToListen = values.isToListen
        favouriteMovementsData =
            values.favouriteMovements.isEmpty ? nil : try? JSONEncoder().encode(values.favouriteMovements)
        discoveredAt = values.discoveredAt
        masterpieceAt = values.masterpieceAt
        toListenAddedAt = values.toListenAddedAt
    }
}

@Model
final class TopComposerEntry {
    var composerID: String = ""
    var position: Int = 0
    var modifiedAt: Date = Date.distantPast

    init(composerID: String, position: Int, modifiedAt: Date) {
        self.composerID = composerID
        self.position = position
        self.modifiedAt = modifiedAt
    }
}

@Model
final class DailyDiscovery {
    var recordID: String = ""
    var day: String = ""
    var workID: String = ""
    var composerID: String = ""
    var createdAt: Date = Date.distantPast

    init(recordID: String, day: LocalDay, workID: String, composerID: String, createdAt: Date) {
        self.recordID = recordID
        self.day = day.iso
        self.workID = workID
        self.composerID = composerID
        self.createdAt = createdAt
    }
}

@Model
final class Profile {
    var recordID: String = ""
    var createdAt: Date = ProfileValues.neverModified
    var givenName: String?
    var onboardedAt: Date?
    var modifiedAt: Date = ProfileValues.neverModified

    init(values: ProfileValues) {
        apply(values)
    }

    var values: ProfileValues {
        ProfileValues(
            recordID: recordID, createdAt: createdAt, givenName: givenName, onboardedAt: onboardedAt,
            modifiedAt: modifiedAt)
    }

    func apply(_ values: ProfileValues) {
        recordID = values.recordID
        createdAt = values.createdAt
        givenName = values.givenName
        onboardedAt = values.onboardedAt
        modifiedAt = values.modifiedAt
    }
}
