import Foundation
import SwiftData
import Testing

@testable import Phony

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

final class TestClock {
    var now = Date(timeIntervalSince1970: 1_797_000_000)

    func advance(_ seconds: TimeInterval = 60) {
        now += seconds
    }
}

struct Fixture {
    let container: ModelContainer
    let context: ModelContext
    let clock = TestClock()
    let store: PersonalStore
    let catalogue: Catalogue

    init() throws {
        container = try PersonalStore.container(.memory)
        context = container.mainContext
        let clock = clock
        store = PersonalStore(context: context, now: { clock.now })
        catalogue = try Catalogue.bundled()
    }

    func records() throws -> [WorkRecord] {
        try context.fetch(FetchDescriptor<WorkRecord>())
    }

    func insert(_ values: WorkRecordValues) {
        context.insert(WorkRecord(values: values))
    }

    func values(_ recordID: String, workID: String, created: TimeInterval, modified: TimeInterval) -> WorkRecordValues {
        WorkRecordValues(
            recordID: recordID, workID: workID, createdAt: clock.now + created, modifiedAt: clock.now + modified
        )
    }
}

struct PersonalStoreTests {
    static let concerto = "23310"
    static let allegro = FavouriteMovement(musicbrainzID: "4e8527ba-caa3-3162-9f52-8028570d5f28", title: "I. Allegro")
    let fixture: Fixture
    var store: PersonalStore { fixture.store }

    init() throws {
        fixture = try Fixture()
    }

    @Test func savesADiscoveryInOneRecord() throws {
        let details = DiscoveryDetails(
            day: LocalDay(iso: "2026-12-18"), rating: .masterpiece, note: "  Stormy.\n", heardLive: true
        )
        try store.saveDiscovery(workID: Self.concerto, details: details)
        fixture.clock.advance()
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .lovedIt, note: " "))
        let records = try fixture.records()
        #expect(records.count == 1)
        let values = try #require(try store.values(for: Self.concerto))
        #expect(values.isDiscovered)
        #expect(values.rating == .lovedIt)
        #expect(values.discoveryDay == nil)
        #expect(values.note == nil)
        #expect(!values.heardLive)
        #expect(values.modifiedAt == fixture.clock.now)
        #expect(values.createdAt == fixture.clock.now - 60)
        #expect(try store.discoveredWorkIDs() == [Self.concerto])
    }

    @Test func keepsHeardLiveInTheStoredRecord() throws {
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(heardLive: true))
        #expect(try fixture.records().map(\.heardLive) == [true])
        #expect(try #require(try store.values(for: Self.concerto)).heardLive)
    }

    @Test func aDiscoveryNeedsNeitherDateNorRating() throws {
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails())
        let values = try #require(try store.values(for: Self.concerto))
        #expect(values.isDiscovered)
        #expect(values.discoveryDay == nil)
        #expect(values.rating == nil)
    }

    @Test func markingDiscoveredRemovesFromToListen() throws {
        try store.setToListen(true, workID: Self.concerto)
        #expect(try #require(try store.values(for: Self.concerto)).isToListen)
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails())
        let values = try #require(try store.values(for: Self.concerto))
        #expect(values.isDiscovered)
        #expect(!values.isToListen)
    }

    @Test func aDiscoveredWorkCanGoBackToToListenAndStayThereWhenEdited() throws {
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails())
        try store.setToListen(true, workID: Self.concerto)
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .enjoyedIt))
        let values = try #require(try store.values(for: Self.concerto))
        #expect(values.isToListen)
        #expect(values.isDiscovered)
        #expect(try fixture.records().count == 1)
    }

    @Test func aRecordLeftWithNothingIsDeleted() throws {
        try store.setToListen(true, workID: Self.concerto)
        try store.setToListen(false, workID: Self.concerto)
        #expect(try fixture.records().isEmpty)
        try store.setToListen(false, workID: Self.concerto)
        #expect(try fixture.records().isEmpty)
    }

    @Test func removingADiscoveryKeepsToListenAndFavourites() throws {
        let details = DiscoveryDetails(
            day: LocalDay(iso: "2026-12-18"), rating: .lovedIt, note: "Note", heardLive: true
        )
        try store.saveDiscovery(workID: Self.concerto, details: details)
        try store.setFavourite(true, movement: Self.allegro, workID: Self.concerto)
        try store.removeDiscovery(workID: Self.concerto)
        let values = try #require(try store.values(for: Self.concerto))
        #expect(!values.isDiscovered)
        #expect(values.discoveryDay == nil)
        #expect(values.rating == nil)
        #expect(values.note == nil)
        #expect(!values.heardLive)
        #expect(values.favouriteMovements == [Self.allegro])
        #expect(try store.discoveredWorkIDs().isEmpty)
    }

    @Test func storesFavouriteMovementsByMusicBrainzIDWithTheirTitle() throws {
        let label = FavouriteMovement(musicbrainzID: nil, title: "II — Andante")
        try store.setFavourite(true, movement: Self.allegro, workID: Self.concerto)
        try store.setFavourite(true, movement: Self.allegro, workID: Self.concerto)
        try store.setFavourite(true, movement: label, workID: Self.concerto)
        #expect(try #require(try store.values(for: Self.concerto)).favouriteMovements == [Self.allegro, label])
        try store.setFavourite(false, movement: Self.allegro, workID: Self.concerto)
        #expect(try #require(try store.values(for: Self.concerto)).favouriteMovements == [label])
    }

    @Test func mergesRecordsOfTheSameWorkAfterASync() throws {
        var older = fixture.values("a", workID: Self.concerto, created: 0, modified: 10)
        older.isToListen = true
        older.note = "From the phone"
        var newer = fixture.values("b", workID: Self.concerto, created: 5, modified: 20)
        newer.isDiscovered = true
        newer.rating = .masterpiece
        newer.note = "From the tablet"
        newer.favouriteMovements = [Self.allegro]
        fixture.insert(newer)
        fixture.insert(older)
        #expect(try #require(try store.values(for: Self.concerto)).rating == .masterpiece)
        try store.reconcile(redirects: [:])
        let records = try fixture.records()
        #expect(records.map(\.recordID) == ["a"])
        let values = try #require(records.first).values
        #expect(values.isDiscovered)
        #expect(values.isToListen)
        #expect(values.rating == .masterpiece)
        #expect(values.note == "From the tablet\n\nFrom the phone")
        #expect(values.favouriteMovements == [Self.allegro])
        #expect(values.createdAt == older.createdAt)
    }

    @Test func anEditMergesDuplicatesBeforeWriting() throws {
        fixture.insert(fixture.values("a", workID: Self.concerto, created: 0, modified: 10))
        var other = fixture.values("b", workID: Self.concerto, created: 5, modified: 20)
        other.isDiscovered = true
        fixture.insert(other)
        try store.setToListen(true, workID: Self.concerto)
        let records = try fixture.records()
        #expect(records.map(\.recordID) == ["a"])
        #expect(records.first?.isDiscovered == true)
        #expect(records.first?.isToListen == true)
    }

    @Test func movesARecordFromARedirectedWorkToTheKeptOne() throws {
        try store.saveDiscovery(workID: "10031", details: DiscoveryDetails(rating: .enjoyedIt))
        let before = try #require(try store.values(for: "10031"))
        fixture.clock.advance()
        try store.reconcile(redirects: try fixture.catalogue.redirects())
        #expect(try store.values(for: "10031") == nil)
        var expected = before
        expected.workID = "9754"
        #expect(try store.values(for: "9754") == expected)
        #expect(try fixture.records().count == 1)
    }

    @Test func mergesAMovedRecordWithTheOneOfTheKeptWork() throws {
        let movement = FavouriteMovement(musicbrainzID: nil, title: "II — Mouvement de menuet")
        try store.setToListen(true, workID: "5113")
        fixture.clock.advance()
        try store.saveDiscovery(
            workID: "5086", details: DiscoveryDetails(day: LocalDay(iso: "2026-12-01"), rating: .lovedIt)
        )
        try store.setFavourite(true, movement: movement, workID: "5086")
        try store.reconcile(redirects: try fixture.catalogue.redirects())
        let records = try fixture.records()
        #expect(records.count == 1)
        let values = try #require(records.first).values
        #expect(values.workID == "5113")
        #expect(values.isDiscovered)
        #expect(values.isToListen)
        #expect(values.rating == .lovedIt)
        #expect(values.discoveryDay == LocalDay(iso: "2026-12-01"))
        #expect(values.favouriteMovements == [movement])
        #expect(try store.discoveredWorkIDs() == ["5113"])
    }

    @Test func reconcilingTwiceChangesNothing() throws {
        try store.saveDiscovery(workID: "5086", details: DiscoveryDetails())
        let redirects = try fixture.catalogue.redirects()
        try store.reconcile(redirects: redirects)
        let once = try fixture.records().map(\.values)
        try store.reconcile(redirects: redirects)
        #expect(try fixture.records().map(\.values) == once)
    }

    @Test func keepsTheTopFourInOrder() throws {
        try store.setTopComposers(["196", "87", "196", "79", "57", "67"])
        #expect(try store.topComposerIDs() == ["196", "87", "79", "57"])
        fixture.clock.advance()
        try store.setTopComposers(["57", "196"])
        #expect(try store.topComposerIDs() == ["57", "196"])
        #expect(try fixture.context.fetch(FetchDescriptor<TopComposerEntry>()).count == 2)
    }

    @Test func dropsAnOlderTopFourThatCameBackFromASync() throws {
        try store.setTopComposers(["57", "196"])
        let stale = fixture.clock.now - 3600
        fixture.context.insert(TopComposerEntry(composerID: "87", position: 0, modifiedAt: stale))
        fixture.context.insert(TopComposerEntry(composerID: "79", position: 1, modifiedAt: stale))
        try store.reconcile(redirects: [:])
        #expect(try store.topComposerIDs() == ["57", "196"])
        #expect(try fixture.context.fetch(FetchDescriptor<TopComposerEntry>()).count == 2)
    }
}

struct DailyDiscoveryTests {
    static let today = LocalDay(iso: "2026-12-18")!
    static let tomorrow = LocalDay(iso: "2026-12-19")!
    let fixture: Fixture
    var store: PersonalStore { fixture.store }

    init() throws {
        fixture = try Fixture()
    }

    func pick(on day: LocalDay, seed: UInt64) throws -> DailyPick? {
        var generator = SeededGenerator(state: seed)
        return try store.dailyDiscovery(on: day, catalogue: fixture.catalogue, using: &generator)
    }

    @Test func picksAnUndiscoveredWorkOfAPriorityComposer() throws {
        let pick = try #require(try pick(on: Self.today, seed: 1))
        #expect(try fixture.catalogue.priorityComposerIDs().contains(pick.composerID))
        #expect(try fixture.catalogue.workIDs(composerID: pick.composerID).contains(pick.workID))
        let work = try #require(try fixture.catalogue.work(id: pick.workID))
        #expect(work.redirectTo == nil)
        #expect(work.summary.composerID == pick.composerID)
    }

    @Test func staysTheSameAllDayEvenOnceDiscovered() throws {
        let first = try #require(try pick(on: Self.today, seed: 1))
        #expect(try pick(on: Self.today, seed: 2) == first)
        try store.saveDiscovery(workID: first.workID, details: DiscoveryDetails())
        #expect(try pick(on: Self.today, seed: 3) == first)
        #expect(try fixture.context.fetch(FetchDescriptor<DailyDiscovery>()).count == 1)
    }

    @Test func drawsAgainTheNextDayAmongUndiscoveredWorks() throws {
        let first = try #require(try pick(on: Self.today, seed: 1))
        try store.saveDiscovery(workID: first.workID, details: DiscoveryDetails())
        let second = try #require(try pick(on: Self.tomorrow, seed: 1))
        #expect(second != first)
        #expect(try pick(on: Self.today, seed: 9) == first)
        #expect(try fixture.context.fetch(FetchDescriptor<DailyDiscovery>()).count == 2)
    }

    @Test func drawsTheComposerFirstThenTheWork() throws {
        let composers = try fixture.catalogue.priorityComposerIDs()
        let works = try Dictionary(
            uniqueKeysWithValues: composers.map { ($0, try fixture.catalogue.workIDs(composerID: $0)) })
        var drawn: [String: Int] = [:]
        for seed in 1...550 {
            var generator = SeededGenerator(state: UInt64(seed))
            let pick = try #require(
                DailyDiscoveryPicker.pick(
                    composerIDs: composers, undiscoveredWorkIDs: { works[$0] ?? [] }, essentialWorkIDs: { _ in [] },
                    using: &generator)
            )
            drawn[pick.composerID, default: 0] += 1
        }
        #expect(drawn.count == 55)
        #expect(try #require(drawn.values.max()) < 30)
    }

    @Test func skipsAComposerWithNothingLeft() {
        for seed in 1...20 {
            var generator = SeededGenerator(state: UInt64(seed))
            let pick = DailyDiscoveryPicker.pick(
                composerIDs: ["196", "57"], undiscoveredWorkIDs: { $0 == "57" ? ["5113"] : [] },
                essentialWorkIDs: { _ in [] }, using: &generator
            )
            #expect(pick == DailyPick(composerID: "57", workID: "5113"))
        }
    }

    @Test func isEmptyWhenEverythingIsDiscovered() throws {
        for composerID in try fixture.catalogue.priorityComposerIDs() {
            for workID in try fixture.catalogue.workIDs(composerID: composerID) {
                fixture.insert(
                    WorkRecordValues(
                        recordID: workID, workID: workID, createdAt: fixture.clock.now, modifiedAt: fixture.clock.now,
                        isDiscovered: true
                    )
                )
            }
        }
        try fixture.context.save()
        #expect(try store.discoveredWorkIDs().count == 10_675)
        #expect(try pick(on: Self.today, seed: 1) == nil)
        #expect(try fixture.context.fetch(FetchDescriptor<DailyDiscovery>()).isEmpty)
    }

    @Test func leavesOneLastWorkThenNothing() throws {
        let ravel = try fixture.catalogue.workIDs(composerID: "57")
        var generator = SeededGenerator(state: 4)
        let discovered = Set(ravel.dropLast())
        let pick = DailyDiscoveryPicker.pick(
            composerIDs: ["57"], undiscoveredWorkIDs: { _ in ravel.filter { !discovered.contains($0) } },
            essentialWorkIDs: { _ in [] }, using: &generator
        )
        #expect(pick == DailyPick(composerID: "57", workID: try #require(ravel.last)))
    }

    private func draws(_ composerID: String, undiscovered: [String], count: Int) throws -> [String] {
        let essential = try fixture.catalogue.essentialWorkIDs(composerID: composerID)
        return try (1...count).map { seed in
            var generator = SeededGenerator(state: UInt64(seed))
            let pick = DailyDiscoveryPicker.pick(
                composerIDs: [composerID], undiscoveredWorkIDs: { _ in undiscovered },
                essentialWorkIDs: { _ in essential }, using: &generator)
            return try #require(pick).workID
        }
    }

    @Test func drawsAnEssentialWorkFourDaysOutOfFiveAndAnyWorkOtherwise() throws {
        let works = try fixture.catalogue.workIDs(composerID: "196")
        let essential = try fixture.catalogue.essentialWorkIDs(composerID: "196")
        #expect(!essential.isEmpty && essential.isSubset(of: works))
        let drawn = try draws("196", undiscovered: works, count: 2000)
        let share = Double(drawn.count(where: essential.contains)) / 2000
        let expected = 0.8 + 0.2 * Double(essential.count) / Double(works.count)
        #expect(abs(share - expected) < 0.03)
    }

    @Test func drawsAmongTheEssentialWorksStillUndiscovered() throws {
        let works = try fixture.catalogue.workIDs(composerID: "57")
        let essential = try fixture.catalogue.essentialWorkIDs(composerID: "57")
        let last = try #require(essential.min())
        let undiscovered = works.filter { !essential.contains($0) || $0 == last }
        let drawn = try draws("57", undiscovered: undiscovered, count: 300)
        #expect(drawn.count { $0 == last } > 210)
        #expect(Set(drawn).isSubset(of: undiscovered))
    }

    @Test func drawsAnyWorkOnceTheEssentialOnesAreDiscovered() throws {
        let essential = try fixture.catalogue.essentialWorkIDs(composerID: "57")
        let others = try fixture.catalogue.workIDs(composerID: "57").filter { !essential.contains($0) }
        let drawn = try draws("57", undiscovered: others, count: 300)
        #expect(Set(drawn).isSubset(of: others))
        #expect(Set(drawn).count > 30)
    }

    @Test func essentialWorksAreTheRecommendedOrPopularOnes() throws {
        let works = try fixture.catalogue.works(composerID: "57")
        #expect(
            try fixture.catalogue.essentialWorkIDs(composerID: "57")
                == Set(works.filter { $0.isPopular || $0.isRecommended }.map(\.id)))
    }

    @Test func aDrawAlreadyStoredIsKeptEvenWhenItIsNotEssential() throws {
        let essential = try fixture.catalogue.essentialWorkIDs(composerID: "57")
        let other = try #require(try fixture.catalogue.workIDs(composerID: "57").first { !essential.contains($0) })
        fixture.context.insert(
            DailyDiscovery(
                recordID: "stored", day: Self.today, workID: other, composerID: "57", createdAt: fixture.clock.now))
        try fixture.context.save()
        for seed in 1...20 {
            #expect(
                try pick(on: Self.today, seed: UInt64(seed)) == DailyPick(composerID: "57", workID: other))
        }
    }

    @Test func keepsTheEarliestRecordOfADayAfterASync() throws {
        let earlier = DailyDiscovery(
            recordID: "a", day: Self.today, workID: "23310", composerID: "196", createdAt: fixture.clock.now
        )
        let later = DailyDiscovery(
            recordID: "b", day: Self.today, workID: "5113", composerID: "57", createdAt: fixture.clock.now + 30
        )
        fixture.context.insert(later)
        fixture.context.insert(earlier)
        #expect(try pick(on: Self.today, seed: 1) == DailyPick(composerID: "196", workID: "23310"))
        #expect(try fixture.context.fetch(FetchDescriptor<DailyDiscovery>()).map(\.recordID) == ["a"])
    }

    @Test func followsARedirectOfTheDailyWork() throws {
        fixture.context.insert(
            DailyDiscovery(
                recordID: "a", day: Self.today, workID: "5086", composerID: "57", createdAt: fixture.clock.now)
        )
        try store.reconcile(redirects: try fixture.catalogue.redirects())
        #expect(try pick(on: Self.today, seed: 1) == DailyPick(composerID: "57", workID: "5113"))
    }
}

struct PersonalExportTests {
    let fixture: Fixture

    init() throws {
        fixture = try Fixture()
    }

    @Test func exportsEveryPersonalRecordAsJSON() throws {
        let store = fixture.store
        let allegro = FavouriteMovement(musicbrainzID: "4e8527ba-caa3-3162-9f52-8028570d5f28", title: "I. Allegro")
        let details = DiscoveryDetails(
            day: LocalDay(iso: "2026-12-18"), rating: .masterpiece, note: "Stormy.", heardLive: true
        )
        try store.saveDiscovery(workID: "23310", details: details)
        try store.setFavourite(true, movement: allegro, workID: "23310")
        fixture.clock.advance()
        try store.setToListen(true, workID: "5113")
        try store.setTopComposers(["196", "57"])
        var generator = SeededGenerator(state: 1)
        let pick = try #require(
            try store.dailyDiscovery(on: DailyDiscoveryTests.today, catalogue: fixture.catalogue, using: &generator)
        )
        let export = try store.export(catalogue: fixture.catalogue)
        let data = try export.json()
        #expect(try PersonalExport.decode(data) == export)

        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["format"] as? String == "phony_personal_export_1")
        #expect(root["catalogue_content_digest"] as? String == fixture.catalogue.contentDigest)
        #expect(root["exported_at"] as? String == "2026-12-11T14:41:00Z")
        let works = try #require(root["works"] as? [[String: Any]])
        #expect(works.count == 2)
        let concerto = try #require(works.first)
        #expect(concerto["work_id"] as? String == "23310")
        #expect(concerto["composer"] as? String == "Mozart")
        #expect(concerto["title"] as? String == "Piano Concerto no. 20 in D minor, K.466")
        #expect(concerto["discovered"] as? Bool == true)
        #expect(concerto["discovery_date"] as? String == "2026-12-18")
        #expect(concerto["rating"] as? Int == 4)
        #expect(concerto["note"] as? String == "Stormy.")
        #expect(concerto["heard_live"] as? Bool == true)
        #expect(concerto["to_listen"] as? Bool == false)
        let movements = try #require(concerto["favourite_movements"] as? [[String: String]])
        #expect(movements == [["musicbrainz_id": "4e8527ba-caa3-3162-9f52-8028570d5f28", "title": "I. Allegro"]])
        let sonatine = try #require(works.last)
        #expect(sonatine["work_id"] as? String == "5113")
        #expect(sonatine["to_listen"] as? Bool == true)
        #expect(sonatine["discovered"] as? Bool == false)
        #expect(sonatine["rating"] == nil)
        #expect(sonatine["discovery_date"] == nil)
        let top = try #require(root["top_composers"] as? [[String: String]])
        #expect(top == [["composer_id": "196", "name": "Mozart"], ["composer_id": "57", "name": "Ravel"]])
        let dailies = try #require(root["daily_discoveries"] as? [[String: String]])
        #expect(dailies == [["day": "2026-12-18", "work_id": pick.workID, "composer_id": pick.composerID]])
    }

    @Test func exportsDuplicatesAsOneMergedWorkWithoutChangingTheStore() throws {
        fixture.insert(fixture.values("a", workID: "23310", created: 0, modified: 10))
        var other = fixture.values("b", workID: "23310", created: 5, modified: 20)
        other.isDiscovered = true
        fixture.insert(other)
        let export = try fixture.store.export(catalogue: fixture.catalogue)
        #expect(export.works.map(\.workID) == ["23310"])
        #expect(export.works.first?.discovered == true)
        #expect(try fixture.records().count == 2)
    }

    @Test func anEmptyStoreExportsEmptyLists() throws {
        let export = try fixture.store.export(catalogue: fixture.catalogue)
        #expect(export.works.isEmpty)
        #expect(export.topComposers.isEmpty)
        #expect(export.dailyDiscoveries.isEmpty)
        #expect(try PersonalExport.decode(try export.json()) == export)
    }
}
