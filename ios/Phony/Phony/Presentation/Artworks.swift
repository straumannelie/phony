import Foundation

nonisolated struct Artwork: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let filename: String
    let title: String
    let shortTitle: String
    let artist: String
    let date: String
    let medium: String
    let museum: String
    let credit: String
    let accessionNumber: String
    let source: String
    let imageSource: String
    let width: Int
    let height: Int
    let license: String
    let licenseURL: String
    let altText: String

    var resourceName: String {
        URL(filePath: filename).deletingPathExtension().lastPathComponent
    }

    var resourceExtension: String {
        URL(filePath: filename).pathExtension
    }
}

nonisolated enum Artworks {
    static let manifestName = "artworks"

    enum LoadError: Error, Equatable {
        case missingManifest
    }

    static func decode(_ data: Data) throws -> [Artwork] {
        try JSONDecoder().decode([Artwork].self, from: data)
    }

    static func bundled(in bundle: Bundle = .main) throws -> [Artwork] {
        guard let url = bundle.url(forResource: manifestName, withExtension: "json") else {
            throw LoadError.missingManifest
        }
        return try decode(Data(contentsOf: url))
    }

    static func artwork(on day: LocalDay, in collection: [Artwork]) -> Artwork? {
        DailyArtwork.index(on: day, count: collection.count).map { collection[$0] }
    }

    static func imageURL(of artwork: Artwork, in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: artwork.resourceName, withExtension: artwork.resourceExtension)
    }
}
