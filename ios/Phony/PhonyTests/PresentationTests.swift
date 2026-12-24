import Foundation
import Testing

@testable import Phony

struct ScoreColourTests {
    @Test func theDigestIsThirtyTwoBitFNV1a() {
        #expect(ScoreColour.digest("") == 0x811C_9DC5)
        #expect(ScoreColour.digest("145") == 0x7429_5BB7)
        #expect(ScoreColour.digest("87") == 0x8B01_9F50)
    }

    @Test(arguments: [
        ("87", 0, 0x274653), ("197", 0, 0x274653), ("196", 3, 0xB6CAD3), ("79", 5, 0xD5DFE0),
        ("80", 5, 0xD5DFE0), ("145", 7, 0xE5CB94),
    ])
    func eachComposerHasAPermanentSlot(composerID: String, slot: Int, paper: UInt32) throws {
        #expect(ScoreColour.slot(composerID: composerID) == slot)
        #expect(ScoreColour.paper(composerID: composerID) == paper)
    }

    @Test func inkIsIvoryOnBlueAndBlueOnTheLightPapers() {
        #expect(ScoreColour.ink(composerID: "87") == 0xF4F0E7)
        #expect(ScoreColour.ink(composerID: "145") == 0x203F4C)
        #expect(ScoreColour.ink(composerID: "196") == 0x203F4C)
    }

    @Test func everyComposerOfTheCatalogueGetsOneOfTheEightPapersWithoutGreen() throws {
        let composers = try Catalogue.bundled().composers()
        let slots = Dictionary(grouping: composers) { ScoreColour.slot(composerID: $0.id) }
        #expect(slots.keys.sorted() == Array(0..<8))
        #expect(Set(composers.map { ScoreColour.paper(composerID: $0.id) }).isSubset(of: Set(ScoreColour.papers)))
    }
}

struct WorkTitleTests {
    let catalogue: Catalogue

    init() throws {
        catalogue = try Catalogue.bundled()
    }

    private func title(_ workID: String) throws -> WorkTitle {
        let work = try #require(try catalogue.work(id: workID))
        return WorkTitle(
            title: work.summary.title, keyTonic: work.keyTonic, keyMode: work.keyMode,
            references: work.summary.references
        )
    }

    @Test func splitsTheKeyAndTheReferenceWhenTheEndOfTheTitleMatchesThem() throws {
        #expect(try title("24527") == WorkTitle(main: "Cello Concerto", key: "E minor", reference: "Op. 85"))
        #expect(try title("3787") == WorkTitle(main: "Cello Concerto No. 1", key: "A minor", reference: "Op. 33"))
        #expect(try title("23310") == WorkTitle(main: "Piano Concerto No. 20", key: "D minor", reference: "K. 466"))
        #expect(try title("9231") == WorkTitle(main: "Cello Suite No. 1", key: "G major", reference: "BWV 1007"))
    }

    @Test func splitsOnlyTheReferenceWhenThereIsNoKey() throws {
        #expect(try title("24494") == WorkTitle(main: "Enigma Variations", key: nil, reference: "Op. 36"))
    }

    @Test func aNicknameInQuotesIsSplitWhenTheRestMatchesTheFields() throws {
        #expect(
            try title("16143")
                == WorkTitle(main: "Symphony No. 3", key: "E-flat major", reference: "Op. 55", nickname: "Eroica"))
        #expect(
            try title("27")
                == WorkTitle(main: "Symphony No. 4", key: "E-flat major", reference: "WAB 104", nickname: "Romantic"))
        #expect(
            try title("10019")
                == WorkTitle(main: "Prelude and Fugue", key: "D minor", reference: "BWV 539", nickname: "Fiddle"))
        #expect(
            try title("11137")
                == WorkTitle(main: "Sonata", key: "C major", reference: "K. 159, L. 104", nickname: "La caccia"))
        #expect(
            try title("103")
                == WorkTitle(main: "Le streghe", key: "D major", reference: "Op. 8, MS 19", nickname: "Witches' Dance"))
        #expect(
            try title("10437")
                == WorkTitle(
                    main: "Studio primo for oboe", key: "C", reference: nil, nickname: "Per l'amico Beginigni"))
        #expect(
            try #require(try catalogue.summary(id: "16143")).displayTitle.detail == "E-flat major, Op. 55 · “Eroica”")
    }

    @Test(arguments: ["101", "2511", "11608", "10717", "19262", "21195", "20814", "15485"])
    func aNicknameStaysInATitleWhoseRestDoesNotMatch(workID: String) throws {
        let split = try title(workID)
        #expect(split.nickname == nil)
        #expect(split.main.hasSuffix("\""))
    }

    @Test func everyNicknameSplitKeepsAllTheWordsOfItsTitle() throws {
        let named = try catalogue.catalogueWorks(CatalogueFilter()).filter { $0.displayTitle.nickname != nil }
        #expect(named.count == 880)
        for work in named {
            let title = work.displayTitle
            #expect(work.title.hasSuffix("\"\(title.nickname ?? "")\""))
            #expect(title.key != nil || title.reference != nil)
            #expect(!title.main.contains("\"") || title.main.filter { $0 == "\"" }.count.isMultiple(of: 2))
        }
    }

    @Test func aFlatOrSharpKeyIsSplitWhetherOrNotTheTitleHasAHyphen() throws {
        for work in try catalogue.catalogueWorks(CatalogueFilter()).prefix(5000) {
            guard let tonic = work.keyTonic, tonic.contains("-"), let mode = work.keyMode else { continue }
            let spaced = "\(tonic.replacing("-", with: " ")) \(mode)"
            if work.title.hasSuffix(" in \(spaced)") {
                #expect(work.displayTitle.key == "\(tonic) \(mode)")
                #expect(!work.displayTitle.main.contains(spaced))
            }
        }
    }

    @Test func keepsTheWholeTitleWhenItsEndDiffersFromTheFields() throws {
        #expect(
            try title("87")
                == WorkTitle(
                    main: "Sonata for Violin and Guitar in G major, Op. 3, No. 2, MS27/2", key: nil, reference: nil
                )
        )
    }

    @Test func aMajorKeyNamedByItsTonicInTheTitleIsNotRepeated() throws {
        let ravel = try #require(
            try catalogue.works(composerID: "57").first { $0.title.hasPrefix("Piano Concerto in G") })
        #expect(ravel.keyTonic == "G" && ravel.keyMode == "major")
        #expect(ravel.displayTitle == WorkTitle(main: "Piano Concerto in G", key: nil, reference: nil))
        #expect(try title("1631") == WorkTitle(main: "Symphony No. 1 in E", key: nil, reference: "Op. 26"))
        #expect(try title("25209").key == nil)
        #expect(try title("24527").key == "E minor")
    }

    @Test func onlyTheWholeTonicWithoutAnotherModeCountsAsNamed() {
        #expect(WorkTitle.names(majorTonic: "E", in: "Rondo in E, for piano"))
        #expect(!WorkTitle.names(majorTonic: "E", in: "Rondo in E flat"))
        #expect(!WorkTitle.names(majorTonic: "E", in: "Rondo in E-flat"))
        #expect(!WorkTitle.names(majorTonic: "E", in: "Rondo in E minor"))
        #expect(!WorkTitle.names(majorTonic: "E", in: "Concerto in Eastern Style"))
    }

    @Test func noTitleOfTheCatalogueShowsItsTonicTwice() throws {
        let repeated = try catalogue.catalogueWorks(CatalogueFilter()).filter { work in
            guard work.keyMode == "major", let tonic = work.keyTonic, work.displayTitle.key != nil else { return false }
            return WorkTitle.names(majorTonic: tonic, in: work.displayTitle.main)
        }
        #expect(repeated.isEmpty)
    }

    @Test func aTitleWithoutStructuredFieldsIsKeptAsItIs() throws {
        #expect(
            try title("2797")
                == WorkTitle(
                    main: "Fantasia on a Theme by Thomas Tallis, for 2 string orchestras", key: nil, reference: nil)
        )
    }

    @Test func summariesCarryTheKeyAndTheReferencesInCatalogueOrder() throws {
        let summary = try #require(try catalogue.summary(id: "87"))
        #expect(summary.keyTonic == "G")
        #expect(summary.keyMode == "major")
        #expect(summary.references.map(\.source) == ["op. 3, no. 2", "MS27"])
        let elgar = try #require(try catalogue.searchWorks("elgar cello concerto").first { $0.id == "24527" })
        #expect(elgar.displayTitle == WorkTitle(main: "Cello Concerto", key: "E minor", reference: "Op. 85"))
        #expect(try catalogue.summary(id: "2797")?.references == [])
    }

    @Test func capitalisesOnlyTheWordsOpAndNo() {
        #expect(WorkTitle.capitalisingNumbers("Sonata no. 2, op. 3, no. 2") == "Sonata No. 2, Op. 3, No. 2")
        #expect(WorkTitle.capitalisingNumbers("Piano. Piano no.") == "Piano. Piano No.")
        #expect(WorkTitle.capitalisingNumbers("Kanon") == "Kanon")
    }

    @Test func theCapitalisationMatchesWordBoundariesOnEveryCatalogueTitle() throws {
        let titles = try Catalogue.bundled().catalogueWorks(CatalogueFilter()).flatMap {
            [$0.title] + $0.references.map(\.source)
        }
        let different = titles.filter {
            WorkTitle.capitalisingNumbers($0) != $0.replacing(/\bop\./, with: "Op.").replacing(/\bno\./, with: "No.")
        }
        #expect(titles.count > 25150)
        #expect(different.isEmpty)
    }
}

struct DailyArtworkTests {
    private static func day(_ offset: Int) -> LocalDay {
        let start = Date(timeIntervalSince1970: 1_798_934_400)
        return LocalDay(date: start + Double(offset) * 86_400, timeZone: .gmt)
    }

    @Test func matchesTheIndependentReferenceForKnownDays() throws {
        let expected = ["2026-12-22": 4, "2026-12-23": 12, "2026-12-24": 14, "2027-01-01": 8]
        for (iso, index) in expected {
            #expect(DailyArtwork.index(on: try #require(LocalDay(iso: iso)), count: 24) == index)
        }
    }

    @Test(arguments: [3, 24, 100])
    func everyCycleShowsEachPaintingOnceAndNeverTheSameTwoDaysRunning(count: Int) throws {
        let first = try #require(DailyArtwork.dayNumber(Self.day(0)))
        let start = (first / count + 1) * count
        var previous: Int?
        for cycle in 0..<4 {
            var seen: Set<Int> = []
            for offset in 0..<count {
                let day = LocalDay(
                    date: Date(timeIntervalSince1970: Double(start + cycle * count + offset) * 86_400), timeZone: .gmt
                )
                let index = try #require(DailyArtwork.index(on: day, count: count))
                #expect((0..<count).contains(index))
                #expect(index != previous)
                seen.insert(index)
                previous = index
            }
            #expect(seen.count == count)
        }
    }

    @Test func smallAndEmptyCollections() throws {
        let day = try #require(LocalDay(iso: "2026-12-23"))
        #expect(DailyArtwork.index(on: day, count: 0) == nil)
        #expect(DailyArtwork.index(on: day, count: 1) == 0)
        let next = try #require(LocalDay(iso: "2026-12-24"))
        #expect(DailyArtwork.index(on: day, count: 2) != DailyArtwork.index(on: next, count: 2))
    }
}

struct ArtworksTests {
    @Test func theBundledManifestDescribesTwentyFourPaintingsThatAreAllBundled() throws {
        let artworks = try Artworks.bundled()
        #expect(artworks.count == 24)
        #expect(Set(artworks.map(\.id)).count == 24)
        for artwork in artworks {
            #expect(Artworks.imageURL(of: artwork) != nil, "\(artwork.id)")
            #expect(artwork.license == "CC0")
            #expect(artwork.museum == "Cleveland Museum of Art")
        }
        let homer = try #require(artworks.first { $0.id == "cma-132366" })
        #expect(homer.artist == "Winslow Homer")
        #expect(homer.resourceName == "cma-132366")
    }

    @Test func theDailyPaintingFollowsTheOrderOfTheManifest() throws {
        let artworks = try Artworks.bundled()
        let day = try #require(LocalDay(iso: "2026-12-23"))
        #expect(Artworks.artwork(on: day, in: artworks) == artworks[12])
        #expect(Artworks.artwork(on: day, in: []) == nil)
    }

    @Test func aLargerManifestNeedsNoOtherChange() throws {
        let one = """
            {"id": "x-1", "filename": "images/x-1.jpg", "title": "T", "shortTitle": "T", "artist": "A", "date": "1900",
             "medium": "m", "museum": "M", "credit": "c", "accessionNumber": "1", "source": "s", "imageSource": "i",
             "width": 900, "height": 600, "license": "CC0", "licenseURL": "l", "altText": "a"}
            """
        let many = "[" + Array(repeating: one, count: 600).joined(separator: ",") + "]"
        let artworks = try Artworks.decode(Data(many.utf8))
        #expect(artworks.count == 600)
        let day = try #require(LocalDay(iso: "2026-12-23"))
        let index = try #require(DailyArtwork.index(on: day, count: 600))
        #expect((0..<600).contains(index))
    }
}

struct ReferenceFormatterTests {
    @Test(arguments: [
        ("9231", "BWV 1007"), ("23310", "K. 466"), ("16143", "Op. 55"), ("27", "WAB 104"), ("13331", "L. 109"),
        ("24527", "Op. 85"),
    ])
    func aReferenceTakesTheTypographyOfItsSystem(workID: String, display: String) throws {
        let summary = try #require(try Catalogue.bundled().summary(id: workID))
        #expect(summary.references.first?.display == display)
    }

    @Test func aKnownPrefixIsFollowedByOneSpace() {
        let formatter = ReferenceFormatter(prefixes: ["bwv", "k", "rv", "op", "anh", "cw", "hob", "mwv"])
        #expect(formatter.display("BWv184", label: "BWV") == "BWV 184")
        #expect(formatter.display("RV.269", label: "RV") == "RV 269")
        #expect(formatter.display("RV 799", label: "RV") == "RV 799")
        #expect(formatter.display("op.68", label: "Op.") == "Op. 68")
        #expect(formatter.display("K.Anh.5", label: "K.") == "K. Anh. 5")
        #expect(formatter.display("ČW 94", label: "ČW") == "ČW 94")
        #expect(formatter.display("Hob.XXXIb:9", label: "Hob.") == "Hob. XXXIb:9")
        #expect(formatter.display("MWVQ26", label: "MWV") == "MWV Q26")
    }

    @Test func anUnknownPrefixIsLeftAsInTheSource() {
        let formatter = ReferenceFormatter(prefixes: ["bwv"])
        #expect(formatter.display("G.vi117", label: "G.") == "G.vi117")
        #expect(formatter.display("K.466", label: "BWV") == "K.466")
    }

    @Test func everyReferenceOfTheCatalogueKeepsItsNumber() throws {
        let compact: (String) -> String = { text in
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .filter { $0 != " " && $0 != "." }
        }
        for reference in try Catalogue.bundled().catalogueWorks(CatalogueFilter()).flatMap(\.references) {
            #expect(compact(reference.display) == compact(reference.source))
            #expect(reference.display.contains(" "))
        }
    }
}
