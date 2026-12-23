import Foundation
import Testing

@testable import Phony

struct MovementTitleTests {
    @Test(arguments: [
        ("I. Adagio – Moderato", "I", "Adagio – Moderato"),
        ("IV. Allegro – Moderato – Allegro ma non troppo", "IV", "Allegro – Moderato – Allegro ma non troppo"),
        ("III. Rondo. Allegro assai", "III", "Rondo. Allegro assai"),
    ])
    func aLeadingRomanNumeralIsSplit(title: String, numeral: String, text: String) {
        #expect(MovementTitle(title) == MovementTitle(numeral: numeral, text: text))
    }

    @Test(arguments: ["I.", "No. 8. Allegretto", "Young Ivan's March", "Act 3", "Teil V, LIII. Choral"])
    func otherTitlesStayWhole(title: String) {
        #expect(MovementTitle(title) == MovementTitle(numeral: nil, text: title))
    }

    @Test(arguments: [
        ("1. Allegro vivace", "I", "Allegro vivace"),
        ("4. Moderato", "IV", "Moderato"),
        ("2. Havasi legelőn", "II", "Havasi legelőn"),
    ])
    func aLeadingArabicNumberBecomesTheSameRomanNumeral(title: String, numeral: String, text: String) {
        #expect(MovementTitle(title) == MovementTitle(numeral: numeral, text: text))
    }

    @Test func romanNumeralsAreWrittenOutAndBounded() {
        #expect(MovementTitle.roman(9) == "IX")
        #expect(MovementTitle.roman(14) == "XIV")
        #expect(MovementTitle.roman(1994) == "MCMXCIV")
        #expect(MovementTitle.roman(0) == nil)
    }

    @Test func theRealArabicNumberedMovementsAreConverted() throws {
        let work = try #require(try Catalogue.bundled().work(id: "14641"))
        #expect(work.movements.map { MovementTitle($0.title).numeral } == ["I", "II", "III", "IV", "V"])
    }

    @Test func theRealMovementsOfElgarsConcertoAreNumbered() throws {
        let work = try #require(try Catalogue.bundled().work(id: "24527"))
        #expect(work.movements.map { MovementTitle($0.title).numeral } == ["I", "II", "III", "IV"])
        #expect(work.summary.composerFullName == "Edward Elgar")
    }
}

nonisolated struct RecentDiscoveriesTests {
    static let zurich = TimeZone(identifier: "Europe/Zurich")!
    static let base = Date(timeIntervalSince1970: 1_797_548_400)

    static func record(_ workID: String, _ id: String, _ change: (inout WorkRecordValues) -> Void) -> WorkRecordValues {
        var values = WorkRecordValues(recordID: id, workID: workID, createdAt: base, modifiedAt: base)
        values.isDiscovered = true
        change(&values)
        return values
    }

    @Test func theMostRecentlyAddedComesFirstWithLegacyFallbacks() {
        let elgar = Self.record("24527", "a") { $0.discoveredAt = Self.base + 3_600 }
        let bolero = Self.record("5044", "b") { $0.discoveryDay = LocalDay(iso: "2026-12-20") }
        let concerto = Self.record("23310", "c") { $0.discoveredAt = Self.base + 7_200 }
        let undated = Self.record("9231", "d") { _ in }
        let ordered = RecentDiscoveries.ordered([undated, bolero, elgar, concerto], timeZone: Self.zurich)
        #expect(ordered.map(\.workID) == ["5044", "23310", "24527", "9231"])
    }

    @Test func duplicatesAreMergedAndWorksNotDiscoveredAreLeftOut() {
        let first = Self.record("24527", "a") { $0.discoveredAt = Self.base + 60 }
        let second = Self.record("24527", "b") {
            $0.discoveredAt = Self.base + 120
            $0.createdAt = Self.base + 120
        }
        let toListen = Self.record("5044", "c") {
            $0.isDiscovered = false
            $0.isToListen = true
        }
        let ordered = RecentDiscoveries.ordered([second, toListen, first], timeZone: Self.zurich)
        #expect(ordered.count == 1)
        #expect(ordered.first?.discoveredAt == Self.base + 60)
    }
}
