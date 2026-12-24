import Foundation

nonisolated struct PersonalExport: Codable, Equatable, Sendable {
    static let currentFormat = "phony_personal_export_1"

    struct WorkEntry: Codable, Equatable, Sendable {
        var workID: String
        var composer: String?
        var title: String?
        var discovered: Bool
        var discoveryDate: LocalDay?
        var rating: Int?
        var note: String?
        var heardLive: Bool
        var toListen: Bool
        var favouriteMovements: [FavouriteMovement]
        var createdAt: Date
        var modifiedAt: Date
        var discoveredAt: Date?
        var masterpieceAt: Date?
        var toListenAddedAt: Date?

        enum CodingKeys: String, CodingKey {
            case workID = "work_id"
            case composer
            case title
            case discovered
            case discoveryDate = "discovery_date"
            case rating
            case note
            case heardLive = "heard_live"
            case toListen = "to_listen"
            case favouriteMovements = "favourite_movements"
            case createdAt = "created_at"
            case modifiedAt = "modified_at"
            case discoveredAt = "discovered_at"
            case masterpieceAt = "masterpiece_at"
            case toListenAddedAt = "to_listen_added_at"
        }
    }

    struct ProfileEntry: Codable, Equatable, Sendable {
        var recordID: String
        var createdAt: Date
        var givenName: String?
        var onboardedAt: Date?

        enum CodingKeys: String, CodingKey {
            case recordID = "record_id"
            case createdAt = "created_at"
            case givenName = "given_name"
            case onboardedAt = "onboarded_at"
        }
    }

    struct TopComposer: Codable, Equatable, Sendable {
        var composerID: String
        var name: String?

        enum CodingKeys: String, CodingKey {
            case composerID = "composer_id"
            case name
        }
    }

    struct DailyEntry: Codable, Equatable, Sendable {
        var day: LocalDay
        var workID: String
        var composerID: String

        enum CodingKeys: String, CodingKey {
            case day
            case workID = "work_id"
            case composerID = "composer_id"
        }
    }

    var format: String
    var exportedAt: Date
    var catalogueContentDigest: String
    var works: [WorkEntry]
    var topComposers: [TopComposer]
    var dailyDiscoveries: [DailyEntry]
    var profile: ProfileEntry?

    enum CodingKeys: String, CodingKey {
        case format
        case exportedAt = "exported_at"
        case catalogueContentDigest = "catalogue_content_digest"
        case works
        case topComposers = "top_composers"
        case dailyDiscoveries = "daily_discoveries"
        case profile
    }

    func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> PersonalExport {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PersonalExport.self, from: data)
    }
}
