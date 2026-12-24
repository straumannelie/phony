import Foundation
import Testing

@testable import Phony

struct CollectionStatisticsTests {
    static let catalogue = try! Catalogue.bundled()
    nonisolated static let today = LocalDay(iso: "2026-12-24")!

    static func statistics(_ records: [WorkRecordValues], today: LocalDay = today) throws -> CollectionStatistics {
        let facts = try catalogue.statisticsFacts(ids: Set(records.map(\.workID)))
        return CollectionStatistics(records, facts: facts, today: today)
    }

    static func discovery(
        _ workID: String, day: String? = nil, rating: Rating? = nil, heardLive: Bool = false
    ) -> WorkRecordValues {
        LibraryListsTests.discovery(workID) {
            $0.discoveryDay = day.flatMap(LocalDay.init(iso:))
            $0.rating = rating
            $0.heardLive = heardLive
        }
    }

    static func discoveries(composer: String, count: Int, where isKept: (WorkSummary) -> Bool = { _ in true }) throws
        -> [WorkRecordValues]
    {
        try catalogue.works(composerID: composer).filter(isKept).prefix(count).map { discovery($0.id) }
    }

    @Test func theTotalCountsDistinctDiscoveriesDatedOrNot() throws {
        let duplicate = LibraryListsTests.discovery("13331", id: "other")
        let statistics = try Self.statistics([
            Self.discovery("13331", day: "2026-12-21"), duplicate, Self.discovery("24527"),
            LibraryListsTests.waiting("16143", after: nil),
        ])
        #expect(statistics.total == 2)
        #expect(statistics.genres.map(\.count).reduce(0, +) == 2)
    }

    @Test func theActivityCoversTheCurrentMonthAndTheElevenBefore() throws {
        var saved = Self.discovery("5112", day: "2026-01-31")
        saved.discoveredAt = LibraryListsTests.base
        let activity = try Self.statistics([
            Self.discovery("13331", day: "2026-12-21"), Self.discovery("24527", day: "2026-12-01"), saved,
            Self.discovery("16143", day: "2025-12-31"), Self.discovery("9231"),
        ]).activity
        #expect(activity.months.map(\.count) == [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2])
        #expect(activity.months.first?.month == JournalMonth(year: 2026, month: 1))
        #expect(activity.undated == 1)
        #expect(StatisticsLabel.period(activity) == "Jan – Dec 2026")
    }

    @Test func theActivityCrossesTheYear() throws {
        let today = try #require(LocalDay(iso: "2027-02-03"))
        let activity = try Self.statistics([Self.discovery("13331", day: "2026-12-21")], today: today).activity
        #expect(activity.months.first?.month == JournalMonth(year: 2026, month: 3))
        #expect(activity.months.last?.month == JournalMonth(year: 2027, month: 2))
        #expect(activity.months[9] == ActivityMonth(month: JournalMonth(year: 2026, month: 12), count: 1))
        #expect(StatisticsLabel.period(activity) == "Mar 2026 – Feb 2027")
        #expect(activity.undated == 0)
        #expect(StatisticsLabel.spoken(activity).contains("December 2026, 1 work; January 2027, 0 works"))
    }

    @Test func theTopComposersAreOrderedByDistinctWorksThenByName() throws {
        let records = try [("198", 2), ("87", 4), ("145", 3), ("189", 2), ("36", 1), ("196", 1)]
            .flatMap { try Self.discoveries(composer: $0, count: $1) }
        let top = try Self.statistics(records).topComposers
        #expect(top.count == CollectionStatistics.topComposerCount)
        #expect(top.prefix(4).map(\.id) == ["87", "145", "189", "198"])
        #expect(top.map(\.discovered) == [4, 3, 2, 2, 1])
        #expect(StatisticsLabel.composersTitle(top.count) == "Top 5 Composers")
        #expect(StatisticsLabel.composersTitle(2) == "Composers")
    }

    @Test func theEssentialsAreTheRecommendedOrPopularWorks() throws {
        let works = try Self.catalogue.works(composerID: "198")
        let essentials = ComposerWorks.essential(works)
        let other = try #require(works.first { !$0.isRecommended && !$0.isPopular })
        let elgar = try #require(
            try Self.statistics([Self.discovery("24527"), Self.discovery(other.id)]).topComposers.first)
        #expect(elgar.discovered == 2)
        #expect(elgar.discoveredEssentials == 1)
        #expect(elgar.essentials == essentials.count)
        #expect(elgar.essentialShare == 1 / Double(essentials.count))
        #expect(StatisticsLabel.essentials(elgar) == "1 / \(essentials.count) essentials")
        #expect(
            StatisticsLabel.spoken(elgar)
                == "Edward Elgar, 2 works, 1 of \(essentials.count) essential works discovered"
        )
    }

    @Test func aComposerWithoutEssentialsHasNoProgress() throws {
        let composer = try #require(
            try Self.catalogue.composers().first {
                $0.workCount > 0
                    && ComposerWorks.essential((try? Self.catalogue.works(composerID: $0.id)) ?? []).isEmpty
            })
        let statistic = try #require(
            try Self.statistics(try Self.discoveries(composer: composer.id, count: 1)).topComposers.first)
        #expect(statistic.essentials == 0)
        #expect(statistic.essentialShare == nil)
        #expect(StatisticsLabel.essentials(statistic) == nil)
        #expect(StatisticsLabel.spoken(statistic) == "\(composer.completeName), 1 work")
    }

    @Test func theErasFollowHistoryAndTheGenresTheirCounts() throws {
        let statistics = try Self.statistics(
            ["13331", "24527", "16143", "16300", "9231", "10164"].map { Self.discovery($0) })
        let order = Eras.ordered(try Self.catalogue.composers())
        let positions = statistics.eras.compactMap { order.firstIndex(of: $0.value) }
        #expect(positions == positions.sorted())
        #expect(statistics.eras.first?.value == "Baroque")
        #expect(statistics.eras.allSatisfy { $0.count > 0 })
        #expect(statistics.eras.map(\.count).reduce(0, +) == 6)
        #expect(statistics.genres.map(\.count) == statistics.genres.map(\.count).sorted(by: >))
        #expect(statistics.genres.map(\.count).reduce(0, +) == 6)
    }

    @Test func theRatingsAddUpToTheTotal() throws {
        let statistics = try Self.statistics([
            Self.discovery("13331", rating: .lovedIt), Self.discovery("24527", rating: .masterpiece),
            Self.discovery("16143", rating: .masterpiece), Self.discovery("9231"),
        ])
        #expect(statistics.ratings.map(\.label) == ["Not for me", "Enjoyed it", "Loved it", "Masterpiece", "Unrated"])
        #expect(statistics.ratings.map(\.count) == [0, 0, 1, 2, 1])
        #expect(statistics.ratings.map(\.count).reduce(0, +) == statistics.total)
    }

    @Test func theConcertsCountWorks() throws {
        let statistics = try Self.statistics([
            Self.discovery("13331", heardLive: true), Self.discovery("24527", heardLive: true), Self.discovery("9231"),
        ])
        #expect(statistics.inConcert == 2)
    }

    @Test func theSoloInstrumentsNeedThreeWorks() throws {
        let concertos = ["24527", "23310", "22248"].map { Self.discovery($0) }
        #expect(try Self.statistics(Array(concertos.prefix(2))).soloInstruments.isEmpty)
        #expect(
            try Self.statistics(concertos).soloInstruments == [
                ValueCount(value: "Cello", count: 2), ValueCount(value: "Piano", count: 1),
            ])
    }

    @Test func theSoloInstrumentsAreHiddenWhenMostConcertosHaveNoKnownSoloist() throws {
        let known = ["24527", "23310", "22248"]
        let unknown = ["22374", "17290", "12155"]
        #expect(try !Self.statistics((known + unknown).map { Self.discovery($0) }).soloInstruments.isEmpty)
        #expect(try Self.statistics((known + unknown + ["2123"]).map { Self.discovery($0) }).soloInstruments.isEmpty)
    }

    @Test func theCommonKeyNeedsFiveLovedWorksAndAClearLead() throws {
        let works = try Self.catalogue.works(composerID: "145")
        let minor = works.filter { $0.keyTonic == "C" && $0.keyMode == "minor" }.map(\.id)
        let major = works.filter { $0.keyTonic == "F" && $0.keyMode == "major" }.map(\.id)
        let key: ([String], Rating?) throws -> ValueCount? = { ids, rating in
            try Self.statistics(ids.map { Self.discovery($0, rating: rating) }).commonKey
        }
        let clear = Array(minor.prefix(3) + major.prefix(2))
        #expect(try key(clear, .lovedIt) == ValueCount(value: "C minor", count: 3))
        #expect(try key(clear, .masterpiece) == ValueCount(value: "C minor", count: 3))
        #expect(try key(clear, .enjoyedIt) == nil)
        #expect(try key(Array(minor.prefix(4)), .lovedIt) == nil)
        #expect(try key(Array(minor.prefix(3) + major.prefix(3)), .lovedIt) == nil)
    }

    @Test func anEmptyCollectionHasNoCategory() throws {
        let statistics = try Self.statistics([])
        #expect(statistics.total == 0)
        #expect(statistics.topComposers.isEmpty && statistics.eras.isEmpty && statistics.genres.isEmpty)
        #expect(statistics.soloInstruments.isEmpty && statistics.commonKey == nil && statistics.inConcert == 0)
        #expect(statistics.activity.months.allSatisfy { $0.count == 0 })
    }

    @Test func theBarsShareOneScaleThatKeepsSmallCollectionsShort() {
        #expect(BarScale.maximum([1, 1]) == 4)
        #expect(BarScale.maximum([3, 32]) == 32)
        #expect(BarScale.share(8, of: 32) == 0.25)
        #expect(BarScale.share(0, of: 4) == 0)
    }
}
