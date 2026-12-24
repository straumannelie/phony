import Foundation
import Testing

@testable import Phony

struct CatalogueTests {
    let catalogue: Catalogue

    init() throws {
        catalogue = try Catalogue.bundled()
    }

    @Test func opensTheBundledCatalogue() throws {
        #expect(catalogue.schemaVersion == 2)
        #expect(catalogue.contentDigest.count == 64)
        #expect(try catalogue.composers().count == 220)
        #expect(try catalogue.priorityComposerIDs().count == 55)
    }

    @Test func refusesWrites() throws {
        let url = try #require(Bundle.main.url(forResource: "phony_catalogue", withExtension: "sqlite"))
        let database = try SQLiteDatabase(readOnlyFileAt: url)
        #expect(throws: SQLiteError.self) {
            try database.rows("CREATE TABLE refused (value TEXT)") { _ in 0 }
        }
        #expect(throws: SQLiteError.self) {
            try database.rows("DELETE FROM redirects") { _ in 0 }
        }
        #expect(try catalogue.redirects().count == 45)
    }

    @Test func opensACopyWhosePathNeedsEscaping() throws {
        let source = try #require(Bundle.main.url(forResource: "phony_catalogue", withExtension: "sqlite"))
        let folder = URL(filePath: NSTemporaryDirectory()).appending(path: "catalogue copy #1 ?%")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let copy = folder.appending(path: "phony_catalogue.sqlite")
        try FileManager.default.copyItem(at: source, to: copy)
        #expect(try Catalogue(url: copy).contentDigest == catalogue.contentDigest)
    }

    @Test func failsOnAMissingFile() {
        #expect(throws: SQLiteError.self) {
            try Catalogue(url: URL(filePath: NSTemporaryDirectory()).appending(path: "no-catalogue.sqlite"))
        }
    }

    @Test func readsAComposer() throws {
        let mozart = try #require(try catalogue.composer(id: "196"))
        #expect(mozart.name == "Mozart")
        #expect(mozart.completeName == "Wolfgang Amadeus Mozart")
        #expect(mozart.years == "1756–1791")
        #expect(mozart.epoch == "Classical")
        #expect(mozart.nationality == "Austrian")
        #expect(mozart.isPriority)
        #expect(mozart.workCount == 556)
        #expect(mozart.biography?.attribution == "Wikipedia contributors")
        #expect(mozart.biography?.license == "CC BY-SA 4.0")
        #expect(try catalogue.composer(id: "no-such-composer") == nil)
    }

    @Test func listsAComposersWorksEssentialFirstWithoutRedirectedEntries() throws {
        let works = try catalogue.works(composerID: "196")
        #expect(works.count == 556)
        #expect(works.prefix(3).map(\.id) == ["23200", "23752", "23310"])
        #expect(works.prefix(3).map(\.isRecommended) == [true, true, true])
        #expect(try catalogue.workIDs(composerID: "196").count == 556)
        let ravel = try catalogue.workIDs(composerID: "57")
        #expect(ravel.contains("5113"))
        #expect(!ravel.contains("5086"))
    }

    @Test func readsAWorkWithItsMovements() throws {
        let work = try #require(try catalogue.work(id: "23310"))
        #expect(work.summary.title == "Piano Concerto no. 20 in D minor, K.466")
        #expect(work.summary.composerName == "Mozart")
        #expect(work.summary.genre == "Orchestral")
        #expect(work.summary.subtitle == nil)
        #expect(work.form == "Concerto")
        #expect(work.key == "D minor")
        #expect(work.composition == "1785")
        #expect(work.summary.references == [CatalogueReference(source: "K.466", display: "K. 466")])
        #expect(work.instruments == ["Piano"])
        #expect(work.soloInstruments == ["Piano"])
        #expect(work.redirectTo == nil)
        #expect(work.movements.map(\.title) == ["I. Allegro", "II. Romanze", "III. Rondo. Allegro assai"])
        #expect(work.movements.first?.musicbrainzID == "4e8527ba-caa3-3162-9f52-8028570d5f28")
    }

    @Test func keepsUnknownFieldsNull() throws {
        let work = try #require(try catalogue.work(id: "23798"))
        #expect(work.summary.title == "Contredanses, K.535a")
        #expect(work.form == nil)
        #expect(work.key == nil)
        #expect(work.composition == nil)
        #expect(work.musicbrainzID == nil)
        #expect(work.movements.isEmpty)
    }

    @Test func readsEverySoloistOfAWork() throws {
        let work = try #require(try catalogue.work(id: "23200"))
        #expect(work.summary.title == "Concerto for Flute and Harp in C major, K.299")
        #expect(work.soloInstruments == ["Flute", "Harp"])
    }

    @Test func readsRedirects() throws {
        let redirects = try catalogue.redirects()
        #expect(redirects["10031"] == "9754")
        #expect(redirects["5086"] == "5113")
        #expect(try catalogue.work(id: "5086")?.redirectTo == "5113")
    }

    @Test(arguments: [
        ("k466", "23310"), ("mozart k466", "23310"), ("kv 466", "23310"), ("k. 466", "23310"), ("K466", "23310"),
        ("bwv 1007", "9231"), ("d960", "21380"), ("op 64 mendelssohn", "16609"), ("boléro", "5044"),
        ("gymnopédie", "13085"), ("dvorak", "22227"), ("elgar violoncelle", "24527"), ("the art of fugue", "10164"),
        ("beethoven 5", "16406"), ("beethoven 9", "16238"), ("mozart 40", "23611"), ("dvorak 9", "22368"),
        ("chopin op 28", "17276"), ("tchaikovsky 6", "7566"), ("rachmaninov 3", "22172"), ("beethoven 7", "16124"),
        ("beethoven", "16406"), ("le sacre", "22505"), ("debussy clair de lune", "13297"), ("la mer", "13331"),
    ])
    func findsTheExpectedWorkFirst(query: String, expected: String) throws {
        #expect(try catalogue.searchWorks(query).first?.id == expected)
    }

    @Test func findsAWorkByOneOfItsMovementsBelowTheWorkTitles() throws {
        let results = try catalogue.searchWorks("clair de lune", limit: 5).map(\.id)
        #expect(results.first == "16375")
        #expect(results.contains("13297"))
    }

    @Test func ranksMozartBeforeScarlattiForK466() throws {
        #expect(try catalogue.searchWorks("kv 466", limit: 3).map(\.id) == ["23310", "11113"])
    }

    @Test(arguments: [
        ("chaikovsky", "79"), ("chostakovitch", "46"), ("haendel", "67"), ("dvorak", "189"), ("bach", "87"),
        ("tchaikowsky", "79"), ("piotr tchaikowsky", "79"),
    ])
    func findsTheExpectedComposerFirst(query: String, expected: String) throws {
        #expect(try catalogue.searchComposers(query).first?.id == expected)
    }

    @Test func anEmptyOrStopWordQueryFindsNothing() throws {
        #expect(try catalogue.searchWorks("  ").isEmpty)
        #expect(try catalogue.searchWorks("the").isEmpty)
        #expect(try catalogue.searchWorks("Straße").isEmpty)
        #expect(try catalogue.searchComposers("").isEmpty)
        #expect(try catalogue.searchComposers("xyzzyq").isEmpty)
    }

    @Test func neverReturnsARedirectedWork() throws {
        #expect(!(try catalogue.searchWorks("ravel sonatine", limit: 50).map(\.id).contains("5086")))
    }

    @Test func usesTheStoredPrefixesAndStopWords() {
        #expect(catalogue.searchExpression("KK 466 und Bach") == #"("k466" OR "kk466" OR "kk 466") AND "bach"*"#)
    }
}
