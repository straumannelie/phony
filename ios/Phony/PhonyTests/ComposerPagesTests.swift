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

struct ComposerWorksTests {
    static let base = Date(timeIntervalSince1970: 1_766_000_000)
    static let zurich = TimeZone(identifier: "Europe/Zurich")!

    static func record(_ workID: String, _ id: String, _ change: (inout WorkRecordValues) -> Void) -> WorkRecordValues {
        var values = WorkRecordValues(recordID: id, workID: workID, createdAt: base, modifiedAt: base)
        values.isDiscovered = true
        change(&values)
        return values
    }

    @Test func essentialWorksAreTheRecommendedOrPopularOnes() throws {
        let works = try Catalogue.bundled().works(composerID: "198")
        let essential = ComposerWorks.essential(works)
        #expect(works.count == 174)
        #expect(
            Set(essential.map(\.id)) == ["24460", "24483", "24488", "24494", "24497", "24521", "24527"])
        #expect(ComposerWorks.essential(try Catalogue.bundled().works(composerID: "145")).count == 35)
    }

    @Test func genresAreCountedInAlphabeticalOrder() throws {
        let genres = ComposerWorks.genres(try Catalogue.bundled().works(composerID: "145"))
        #expect(
            genres == [
                GenreCount(genre: "Chamber", count: 108), GenreCount(genre: "Keyboard", count: 98),
                GenreCount(genre: "Orchestral", count: 44), GenreCount(genre: "Stage", count: 7),
                GenreCount(genre: "Vocal", count: 87),
            ])
    }

    @Test func theAlphabeticalOrderUsesTheDisplayedTitle() throws {
        let works = ComposerWorks.alphabetical(try Catalogue.bundled().works(composerID: "198"))
        #expect(works.count == 174)
        let titles = works.map(\.displayTitle.main)
        #expect(titles == titles.sorted { TitleSortKey.make($0) <= TitleSortKey.make($1) })
        #expect(works.firstIndex { $0.id == "24527" }! < works.firstIndex { $0.id == "24494" }!)
    }

    @Test func theSortKeyIgnoresCaseAndAccentsAndReadsNumbers() {
        let titles = ["Symphony No. 10", "élégie", "Symphony No. 2", "Ecossaise", "fantasia", "Symphony no. 1"]
        #expect(
            titles.sorted { TitleSortKey.make($0) < TitleSortKey.make($1) } == [
                "Ecossaise", "élégie", "fantasia", "Symphony no. 1", "Symphony No. 2", "Symphony No. 10",
            ])
    }

    @Test func discoveriesAreMergedPerWorkAndLimitedToTheComposer() throws {
        let workIDs = Set(try Catalogue.bundled().workIDs(composerID: "198"))
        let first = Self.record("24527", "a") { $0.discoveryDay = LocalDay(iso: "2026-12-12") }
        let duplicate = Self.record("24527", "b") { $0.rating = .masterpiece }
        let toListen = Self.record("24494", "c") {
            $0.isDiscovered = false
            $0.isToListen = true
        }
        let other = Self.record("5044", "d") { _ in }
        let discovered = ComposerWorks.discovered([first, duplicate, toListen, other], among: workIDs)
        #expect(discovered.map(\.workID) == ["24527"])
        #expect(discovered.first?.rating == .masterpiece)
    }

    @Test func discoveriesAreGroupedByYearWithUndatedLast() {
        let cello = Self.record("24527", "a") { $0.discoveryDay = LocalDay(iso: "2026-12-12") }
        let enigma = Self.record("24494", "b") { $0.discoveryDay = LocalDay(iso: "2025-03-01") }
        let violin = Self.record("24488", "c") { $0.discoveryDay = LocalDay(iso: "2026-06-21") }
        let gerontius = Self.record("24483", "d") { $0.discoveredAt = Self.base + 60 }
        let cockaigne = Self.record("24497", "e") { $0.discoveredAt = Self.base + 120 }
        let sections = DiscoveriesByDate.sections(
            [gerontius, enigma, cello, cockaigne, violin], timeZone: Self.zurich)
        #expect(sections.map(\.year) == [2026, 2025, nil])
        #expect(sections.map { $0.discoveries.map(\.workID) } == [["24527", "24488"], ["24494"], ["24497", "24483"]])
    }

    @Test func theDetailJoinsTheKeyAndTheReference() throws {
        let cello = try #require(try Catalogue.bundled().summary(id: "24527"))
        #expect(cello.displayTitle.detail == "E minor, Op. 85")
    }
}

struct CompositionYearsTests {
    @Test(arguments: [
        ("24527", "1919"), ("3916", "1937"), ("16112", "1798–1822"), ("1601", "1892"),
    ])
    func onlyTheYearsOfTheCompositionAreShown(id: String, years: String) throws {
        let work = try #require(try Catalogue.bundled().work(id: id))
        #expect(work.compositionYears == years)
    }
}

struct ComposerSectionsTests {
    static let all = try! Catalogue.bundled().composers()

    @Test func theMainComposersComeFirstThenTheOthersAlphabetically() {
        let sections = ComposerSections.sections(all: Self.all, found: nil, era: nil)
        #expect(sections.map(\.title) == ["Main Composers", "More Composers"])
        #expect(sections.map(\.composers.count) == [55, 165])
        #expect(sections[0].composers.prefix(2).map(\.id) == ["27", "87"])
        #expect(sections[1].composers.prefix(3).map(\.id) == ["149", "130", "216"])
    }

    @Test func theEraFilterAndTheSearchApplyToBothSections() throws {
        let baroque = ComposerSections.sections(all: Self.all, found: nil, era: "Baroque")
        #expect(baroque.map { $0.composers.count } == [6, 16])
        let found = try Catalogue.bundled().searchComposers("bach", limit: 60)
        let bach = ComposerSections.sections(all: Self.all, found: found, era: nil)
        #expect(bach.map { $0.composers.map(\.id) } == [["87"], ["192", "109"]])
    }

    @Test func anEmptySectionIsHidden() {
        let sections = ComposerSections.sections(all: Self.all, found: nil, era: "21st Century")
        #expect(sections.map(\.title) == ["More Composers"])
        #expect(sections.first?.composers.count == 4)
    }

    @Test func theIndexJumpsToTheMainComposersFirst() {
        let sections = ComposerSections.sections(all: Self.all, found: nil, era: nil)
        #expect(ComposerSections.target(for: "A", in: sections)?.id == "27")
        #expect(ComposerSections.target(for: "J", in: sections)?.id == "96")
        #expect(ComposerSections.letters(in: sections).first == "A")
        #expect(!ComposerSections.letters(in: sections).contains("Q"))
    }
}
