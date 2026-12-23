import Foundation
import Testing

@testable import Phony

struct ComposerNameTests {
    @Test(arguments: [
        ("145", "Ludwig van", "Beethoven"),
        ("198", "Edward", "Elgar"),
        ("87", "Johann Sebastian", "Bach"),
    ])
    func theGivenNameIsTheCompleteNameMinusTheShortName(id: String, given: String, family: String) throws {
        let composer = try #require(try Catalogue.bundled().composer(id: id))
        #expect(ComposerName(composer) == ComposerName(given: given, family: family))
    }

    @Test(arguments: [("109", "Johann Christian Bach"), ("192", "Carl Philipp Emanuel Bach"), ("96", "Leoš Janáček")])
    func aShortNameThatIsNotASuffixKeepsTheCompleteNameWhole(id: String, complete: String) throws {
        let composer = try #require(try Catalogue.bundled().composer(id: id))
        #expect(ComposerName(composer) == ComposerName(given: nil, family: complete))
    }

    @Test func everyCatalogueComposerGetsANonEmptyName() throws {
        let composers = try Catalogue.bundled().composers()
        #expect(composers.count == 220)
        #expect(composers.allSatisfy { !ComposerName($0).family.isEmpty })
        #expect(composers.filter { ComposerName($0).given == nil }.count == 8)
    }

    @Test func erasAreOrderedByTheirEarliestBirthYear() throws {
        let eras = Eras.ordered(try Catalogue.bundled().composers())
        #expect(
            eras == [
                "Medieval", "Renaissance", "Baroque", "Classical", "Early Romantic", "Romantic", "Late Romantic",
                "20th Century", "Post-War", "21st Century",
            ])
    }
}

struct ExternalSearchTests {
    @Test func spotifyAndYouTubeSearchTheComposerAndTheTitle() throws {
        let work = try #require(try Catalogue.bundled().summary(id: "24527"))
        let spotify = ExternalSearch.spotify(composer: work.composerFullName, title: work.title)
        #expect(
            spotify?.absoluteString
                == "https://open.spotify.com/search/Edward%20Elgar%20Cello%20Concerto%20in%20E%20minor,%20Op.%2085")
        let youtube = try #require(ExternalSearch.youtube(composer: work.composerFullName, title: work.title))
        let components = URLComponents(url: youtube, resolvingAgainstBaseURL: false)
        #expect(components?.host == "www.youtube.com")
        #expect(components?.queryItems?.first?.value == "Edward Elgar Cello Concerto in E minor, Op. 85")
    }
}

struct PortraitCacheTests {
    static let beethoven = URL(string: "https://assets.openopus.org/portraits/72548029-1568084904.jpg")!

    @Test func theFileNameComesFromTheOpenOpusURL() {
        #expect(PortraitCache.fileName(for: Self.beethoven) == "72548029-1568084904.jpg")
    }

    @Test func aCachedPortraitIsReadWithoutTheNetwork() async throws {
        let directory = URL.temporaryDirectory.appending(path: "portraits-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let painting = try #require(Bundle.main.url(forResource: "cma-132366", withExtension: "jpg"))
        let data = try Data(contentsOf: painting)
        try data.write(to: directory.appending(path: PortraitCache.fileName(for: Self.beethoven)))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = []
        configuration.timeoutIntervalForResource = 1
        let cache = PortraitCache(directory: directory, session: URLSession(configuration: configuration))
        #expect(await cache.data(for: Self.beethoven) == data)
        #expect(await cache.cachedData(for: URL(string: "https://assets.openopus.org/portraits/missing.jpg")!) == nil)
    }
}
