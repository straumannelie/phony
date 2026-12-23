import Foundation
import Testing

@testable import Phony

struct RecordDatesTests {
    static let concerto = "23310"
    let fixture: Fixture
    var store: PersonalStore { fixture.store }

    init() throws {
        fixture = try Fixture()
    }

    private func values() throws -> WorkRecordValues {
        try #require(try store.values(for: Self.concerto))
    }

    @Test func discoveringSetsDiscoveredAtAndEditingKeepsIt() throws {
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails())
        let discovered = fixture.clock.now
        #expect(try values().discoveredAt == discovered)
        fixture.clock.advance()
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .lovedIt, note: "Again"))
        #expect(try values().discoveredAt == discovered)
    }

    @Test func removingTheDiscoveryClearsDiscoveredAtAndADiscoveryLaterSetsItAgain() throws {
        try store.setToListen(true, workID: Self.concerto)
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .masterpiece))
        fixture.clock.advance()
        try store.removeDiscovery(workID: Self.concerto)
        try store.setToListen(true, workID: Self.concerto)
        let removed = try values()
        #expect(removed.discoveredAt == nil)
        #expect(removed.masterpieceAt == nil)
        fixture.clock.advance()
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails())
        #expect(try values().discoveredAt == fixture.clock.now)
    }

    @Test func masterpieceAtIsTheMomentTheRatingBecomesMasterpiece() throws {
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .lovedIt))
        #expect(try values().masterpieceAt == nil)
        fixture.clock.advance()
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .masterpiece))
        let rated = fixture.clock.now
        #expect(try values().masterpieceAt == rated)
        #expect(try values().discoveredAt == rated - 60)
        fixture.clock.advance()
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .masterpiece, note: "Yes"))
        #expect(try values().masterpieceAt == rated)
        fixture.clock.advance()
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .enjoyedIt))
        #expect(try values().masterpieceAt == nil)
    }

    @Test func toListenAddedAtFollowsTheListAndADiscoveryClearsIt() throws {
        try store.setToListen(true, workID: Self.concerto)
        let added = fixture.clock.now
        fixture.clock.advance()
        try store.setToListen(true, workID: Self.concerto)
        #expect(try values().toListenAddedAt == added)
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails())
        #expect(try values().toListenAddedAt == nil)
        fixture.clock.advance()
        try store.setToListen(true, workID: Self.concerto)
        #expect(try values().toListenAddedAt == fixture.clock.now)
        try store.setToListen(false, workID: Self.concerto)
        #expect(try values().toListenAddedAt == nil)
    }

    @Test func existingRecordsFallBackToTheDiscoveryDayThenTheCreationDate() throws {
        let zurich = try #require(TimeZone(identifier: "Europe/Zurich"))
        let created = Date(timeIntervalSince1970: 1_797_000_000)
        var legacy = WorkRecordValues(recordID: "a", workID: Self.concerto, createdAt: created, modifiedAt: created)
        #expect(legacy.effectiveDiscoveredAt(in: zurich) == nil)
        legacy.isDiscovered = true
        #expect(legacy.effectiveDiscoveredAt(in: zurich) == created)
        legacy.discoveryDay = LocalDay(iso: "2026-12-18")
        let midnight = Date(timeIntervalSince1970: 1_797_548_400)
        #expect(legacy.effectiveDiscoveredAt(in: zurich) == midnight)
        let later = created + 3600
        legacy.discoveredAt = later
        #expect(legacy.effectiveDiscoveredAt(in: zurich) == later)
    }

    @Test func masterpieceAndToListenFallBackToTheCreationDate() throws {
        let created = Date(timeIntervalSince1970: 1_797_000_000)
        var legacy = WorkRecordValues(recordID: "a", workID: Self.concerto, createdAt: created, modifiedAt: created)
        #expect(legacy.effectiveMasterpieceAt == nil)
        #expect(legacy.effectiveToListenAddedAt == nil)
        legacy.isDiscovered = true
        legacy.rating = .lovedIt
        #expect(legacy.effectiveMasterpieceAt == nil)
        legacy.rating = .masterpiece
        legacy.isToListen = true
        #expect(legacy.effectiveMasterpieceAt == created)
        #expect(legacy.effectiveToListenAddedAt == created)
        legacy.masterpieceAt = created + 10
        legacy.toListenAddedAt = created + 20
        #expect(legacy.effectiveMasterpieceAt == created + 10)
        #expect(legacy.effectiveToListenAddedAt == created + 20)
    }

    @Test func aMergeKeepsTheEarliestDiscoveryAndToListenDates() throws {
        var older = MergeTests.values("a", created: 10, modified: 20)
        older.isDiscovered = true
        older.discoveredAt = Date(timeIntervalSince1970: 300)
        older.isToListen = true
        older.toListenAddedAt = Date(timeIntervalSince1970: 50)
        var newer = MergeTests.values("b", created: 30, modified: 40)
        newer.isDiscovered = true
        newer.discoveredAt = Date(timeIntervalSince1970: 200)
        newer.isToListen = true
        newer.toListenAddedAt = Date(timeIntervalSince1970: 90)
        let kept = try #require(WorkRecordMerge.merge([older, newer])).kept
        #expect(kept.discoveredAt == Date(timeIntervalSince1970: 200))
        #expect(kept.toListenAddedAt == Date(timeIntervalSince1970: 50))
    }

    @Test func aMergeIgnoresDatesOfRecordsNotInThatState() throws {
        var older = MergeTests.values("a", created: 10, modified: 20)
        older.discoveredAt = Date(timeIntervalSince1970: 100)
        var newer = MergeTests.values("b", created: 30, modified: 40)
        newer.isDiscovered = true
        newer.discoveredAt = Date(timeIntervalSince1970: 200)
        let kept = try #require(WorkRecordMerge.merge([older, newer])).kept
        #expect(kept.discoveredAt == Date(timeIntervalSince1970: 200))
        #expect(kept.toListenAddedAt == nil)
    }

    @Test func aMergeWithALegacyRecordLetsTheFallbackApply() throws {
        var legacy = MergeTests.values("a", created: 10, modified: 20)
        legacy.isDiscovered = true
        var newer = MergeTests.values("b", created: 30, modified: 40)
        newer.isDiscovered = true
        newer.discoveredAt = Date(timeIntervalSince1970: 200)
        let kept = try #require(WorkRecordMerge.merge([legacy, newer])).kept
        #expect(kept.discoveredAt == nil)
        #expect(kept.effectiveDiscoveredAt(in: .gmt) == Date(timeIntervalSince1970: 10))
    }

    @Test func aMergeTakesMasterpieceAtFromTheRecordWhoseRatingIsKept() throws {
        var older = MergeTests.values("a", created: 10, modified: 20)
        older.isDiscovered = true
        older.rating = .masterpiece
        older.masterpieceAt = Date(timeIntervalSince1970: 15)
        var newer = MergeTests.values("b", created: 30, modified: 40)
        newer.isDiscovered = true
        newer.rating = .masterpiece
        newer.masterpieceAt = Date(timeIntervalSince1970: 35)
        #expect(try #require(WorkRecordMerge.merge([older, newer])).kept.masterpieceAt == newer.masterpieceAt)
        newer.rating = .lovedIt
        #expect(try #require(WorkRecordMerge.merge([older, newer])).kept.masterpieceAt == nil)
        newer.rating = nil
        #expect(try #require(WorkRecordMerge.merge([older, newer])).kept.masterpieceAt == older.masterpieceAt)
    }

    @Test func theDatesSurviveTheStoredRecord() throws {
        try store.setToListen(true, workID: Self.concerto)
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .masterpiece))
        try store.setToListen(true, workID: Self.concerto)
        let stored = try #require(try fixture.records().first)
        #expect(stored.discoveredAt == fixture.clock.now)
        #expect(stored.masterpieceAt == fixture.clock.now)
        #expect(stored.toListenAddedAt == fixture.clock.now)
    }

    @Test func favouriteMovementsAreSavedWithTheDiscoveryOrKeptWhenNotGiven() throws {
        let romanze = FavouriteMovement(musicbrainzID: nil, title: "II. Romanze")
        try store.setFavourite(true, movement: romanze, workID: Self.concerto)
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(rating: .lovedIt))
        #expect(try values().favouriteMovements == [romanze])
        try store.saveDiscovery(workID: Self.concerto, details: DiscoveryDetails(favouriteMovements: []))
        #expect(try values().favouriteMovements == [])
    }
}
