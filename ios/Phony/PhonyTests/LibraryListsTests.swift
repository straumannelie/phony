import Foundation
import Testing

@testable import Phony

struct LibraryListsTests {
    static let catalogue = try! Catalogue.bundled()
    nonisolated static let zurich = TimeZone(identifier: "Europe/Zurich")!
    nonisolated static let base = Date(timeIntervalSince1970: 1_797_548_400)
    nonisolated static let elgarConcerto = "24527"
    nonisolated static let bachSuite = "9231"
    nonisolated static let beethovenThird = "16143"
    nonisolated static let beethovenSonata = "16300"
    nonisolated static let dvorakSeventh = "22259"
    nonisolated static let laValse = "5112"
    nonisolated static let laMer = "13331"

    nonisolated static func discovery(
        _ workID: String, id: String? = nil, _ change: (inout WorkRecordValues) -> Void = { _ in }
    ) -> WorkRecordValues {
        var values = WorkRecordValues(recordID: id ?? workID, workID: workID, createdAt: base, modifiedAt: base)
        values.isDiscovered = true
        change(&values)
        return values
    }

    static func waiting(_ workID: String, after seconds: TimeInterval?) -> WorkRecordValues {
        discovery(workID) {
            $0.isDiscovered = false
            $0.isToListen = true
            $0.toListenAddedAt = seconds.map { base + $0 }
        }
    }

    @Test func theLatestMasterpieceComesFirstAndLegacyOnesFallBackToTheirCreation() {
        let records = [
            Self.discovery(Self.beethovenThird) { $0.rating = .masterpiece },
            Self.discovery(Self.elgarConcerto) {
                $0.rating = .masterpiece
                $0.masterpieceAt = Self.base + 60
            },
            Self.discovery(Self.bachSuite) {
                $0.rating = .masterpiece
                $0.masterpieceAt = Self.base + 120
                $0.discoveryDay = LocalDay(iso: "2020-01-01")
            },
            Self.discovery(Self.laValse) { $0.rating = .lovedIt },
        ]
        #expect(
            PersonalCollection.masterpieces(records).map(\.workID)
                == [Self.bachSuite, Self.elgarConcerto, Self.beethovenThird])
    }

    @Test func toListenSortsByDateComposerAndTitle() throws {
        let records = PersonalCollection.toListen([
            Self.waiting(Self.elgarConcerto, after: 60), Self.waiting(Self.dvorakSeventh, after: 180),
            Self.waiting(Self.beethovenThird, after: nil), Self.waiting(Self.beethovenSonata, after: 120),
            Self.discovery(Self.laValse),
        ])
        let works = WorkLists.listed(
            records, summaries: try Self.catalogue.summaries(ids: Set(records.map(\.workID))))
        #expect(
            WorkLists.ordered(works, by: .dateAdded).map(\.id)
                == [Self.dvorakSeventh, Self.beethovenSonata, Self.elgarConcerto, Self.beethovenThird])
        #expect(
            WorkLists.ordered(works, by: .composer).map(\.id)
                == [Self.beethovenSonata, Self.beethovenThird, Self.dvorakSeventh, Self.elgarConcerto])
        #expect(
            WorkLists.ordered(works, by: .title).map(\.id)
                == [Self.elgarConcerto, Self.beethovenSonata, Self.beethovenThird, Self.dvorakSeventh])
    }

    @Test func discoveriesAreGroupedByComposerWithTheirSplitNames() throws {
        let records = PersonalCollection.discoveries([
            Self.discovery(Self.elgarConcerto), Self.discovery(Self.beethovenThird),
            Self.discovery(Self.beethovenSonata), Self.waiting(Self.laValse, after: 0),
        ])
        let works = WorkLists.listed(
            records, summaries: try Self.catalogue.summaries(ids: Set(records.map(\.workID))))
        let groups = WorkLists.grouped(works)
        #expect(
            groups.map(\.name) == [
                ComposerName(given: "Ludwig van", family: "Beethoven"), ComposerName(given: "Edward", family: "Elgar"),
            ])
        #expect(
            groups.map { $0.works.map(\.id) } == [[Self.beethovenSonata, Self.beethovenThird], [Self.elgarConcerto]])
    }

    @Test func duplicatesOfOneWorkCountOnce() {
        let records = [Self.discovery(Self.laMer, id: "a"), Self.discovery(Self.laMer, id: "b")]
        #expect(PersonalCollection.discoveries(records).count == 1)
    }

    @Test(arguments: [
        ("cello", [elgarConcerto, bachSuite, beethovenSonata]),
        ("beethoven", [beethovenThird, beethovenSonata, "16259"]), ("violin quartet", nil),
        ("beethoven cel", [beethovenSonata]), ("bwv 1007", [bachSuite]), ("  ", [String]()), ("la ", [String]()),
        ("romanze", nil),
    ])
    func theSearchReadsTitlesAndComposersOnly(text: String, expected: [String]?) throws {
        let ids: Set = [
            Self.elgarConcerto, Self.bachSuite, Self.beethovenThird, Self.beethovenSonata, Self.laMer, "23310", "16259",
        ]
        let found = try Self.catalogue.workIDs(matching: text, among: ids)
        guard let expected else {
            #expect(found.isEmpty)
            return
        }
        #expect(found == (expected.isEmpty ? ids : Set(expected)))
    }

    @Test func summariesAreReadTogetherAndUnknownWorksLeftOut() throws {
        let found = try Self.catalogue.summaries(ids: [Self.laMer, Self.laValse, "nothing"])
        #expect(Set(found.keys) == [Self.laMer, Self.laValse])
        #expect(found[Self.laMer] == (try Self.catalogue.summary(id: Self.laMer)))
        #expect(try Self.catalogue.summaries(ids: []).isEmpty)
    }

    @Test func thePossessiveNeedsAName() {
        #expect(GivenName.possessive("Elie") == "Elie’s")
        #expect(GivenName.possessive(" ") == nil)
        #expect(GivenName.possessive(nil) == nil)
    }

    @Test func onlyTheIvoryScoresNeedAnOutline() throws {
        for composer in try Self.catalogue.composers() {
            #expect(
                ScoreColour.needsOutline(composerID: composer.id)
                    == (ScoreColour.paper(composerID: composer.id) == 0xEAE5D9))
        }
    }
}

nonisolated struct JournalTests {
    static let today = LocalDay(iso: "2026-12-24")!

    static func discovery(_ workID: String, on day: String?, after seconds: TimeInterval = 0, live: Bool = false)
        -> WorkRecordValues
    {
        LibraryListsTests.discovery(workID) {
            $0.discoveryDay = day.flatMap(LocalDay.init(iso:))
            $0.discoveredAt = LibraryListsTests.base + seconds
            $0.heardLive = live
        }
    }

    static let journal = Journal(
        [
            discovery("5112", on: "2026-12-12", after: 60, live: true),
            discovery("24527", on: "2026-12-12", after: 30, live: true),
            discovery("13331", on: "2026-12-21"),
            discovery("9231", on: "2026-10-04"),
            discovery("16143", on: "2024-02-29"),
            discovery("4552", on: nil),
        ],
        timeZone: LibraryListsTests.zurich
    )

    @Test func aMonthListsItsDaysFromTheLatestAndGroupsOneDay() {
        let december = Self.journal.days(in: JournalMonth(year: 2026, month: 12))
        #expect(december.map(\.day.iso) == ["2026-12-21", "2026-12-12"])
        #expect(december.last?.entries.map(\.workID) == ["24527", "5112"])
        #expect(Self.journal.days(in: JournalMonth(year: 2026, month: 11)).isEmpty)
    }

    @Test func undatedDiscoveriesAreLeftOut() {
        #expect(!Self.journal.days.flatMap(\.entries).contains { $0.workID == "4552" })
        #expect(Self.journal.months.count == 3)
    }

    @Test func theJournalOpensOnTheCurrentMonthOrTheLatestOne() {
        #expect(Self.journal.openingMonth(today: Self.today) == JournalMonth(year: 2026, month: 12))
        let later = LocalDay(iso: "2027-03-01")!
        #expect(Self.journal.openingMonth(today: later) == JournalMonth(year: 2026, month: 12))
        #expect(Self.journal.years(today: later) == 2024...2027)
        let empty = Journal([], timeZone: LibraryListsTests.zurich)
        #expect(empty.openingMonth(today: later) == JournalMonth(year: 2027, month: 3))
        #expect(empty.years(today: later) == 2027...2027)
    }

    @Test func aDayKeepsItsConcertWorksApart() throws {
        let concert = try #require(Self.journal.day(LocalDay(iso: "2026-12-12")!))
        #expect(concert.isWhollyInConcert)
        let mixed = JournalDay(
            day: concert.day, entries: concert.entries + [Self.discovery("13331", on: "2026-12-12")])
        #expect(!mixed.isWhollyInConcert)
        #expect(mixed.concertEntries.map(\.workID) == ["24527", "5112"])
        #expect(Self.journal.day(LocalDay(iso: "2026-12-13")!) == nil)
    }

    @Test func labelsAreInEnglish() {
        let day = LocalDay(iso: "2026-12-12")!
        #expect(JournalLabel.day(day) == "Saturday, 12 December 2026")
        #expect(JournalLabel.month(JournalMonth(day)) == "December 2026")
        #expect(JournalLabel.shortWeekday(day) == "SAT")
        #expect(JournalLabel.dayNumber(LocalDay(iso: "2026-10-04")!) == "04")
        #expect(
            (1...12).map(JournalLabel.shortMonthName).joined(separator: " ")
                == "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec")
    }
}
