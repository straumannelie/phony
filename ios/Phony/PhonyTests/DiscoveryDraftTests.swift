import Foundation
import Testing

@testable import Phony

struct DiscoveryDraftTests {
    nonisolated static let paris = TimeZone(identifier: "Europe/Paris")!
    nonisolated static let now = Date(timeIntervalSince1970: 1_797_939_000)

    nonisolated static func record(_ change: (inout WorkRecordValues) -> Void) -> WorkRecordValues {
        var values = WorkRecordValues(recordID: "record", workID: "23310", createdAt: now, modifiedAt: now)
        change(&values)
        return values
    }

    @Test(arguments: [nil, record { $0.isToListen = true }])
    func aNewDiscoveryIsDatedTodayByDefault(values: WorkRecordValues?) {
        let draft = DiscoveryDraft(values: values, now: Self.now, timeZone: Self.paris)
        #expect(draft.hasDate)
        #expect(
            draft.details(in: Self.paris)
                == DiscoveryDetails(day: LocalDay(iso: "2026-12-22"), note: "", favouriteMovements: []))
    }

    @Test func theDefaultDateCanBeSwitchedOff() {
        var draft = DiscoveryDraft(values: nil, now: Self.now, timeZone: Self.paris)
        draft.hasDate = false
        #expect(draft.details(in: Self.paris).day == nil)
    }

    @Test func editingAnUndatedDiscoveryKeepsItUndated() {
        let values = Self.record {
            $0.isDiscovered = true
            $0.rating = .lovedIt
            $0.note = "Note"
            $0.heardLive = true
        }
        let draft = DiscoveryDraft(values: values, now: Self.now, timeZone: Self.paris)
        #expect(!draft.hasDate)
        #expect(
            draft.details(in: Self.paris)
                == DiscoveryDetails(
                    day: nil, rating: .lovedIt, note: "Note", heardLive: true, favouriteMovements: []))
    }

    @Test func editingADatedDiscoveryKeepsItsDay() {
        let values = Self.record {
            $0.isDiscovered = true
            $0.discoveryDay = LocalDay(iso: "2026-12-18")
        }
        let draft = DiscoveryDraft(values: values, now: Self.now, timeZone: Self.paris)
        #expect(draft.hasDate)
        #expect(draft.details(in: Self.paris).day == LocalDay(iso: "2026-12-18"))
    }

    @Test func aSecondTapOnTheChosenRatingRemovesIt() {
        var draft = DiscoveryDraft(values: nil, now: Self.now, timeZone: Self.paris)
        draft.choose(.lovedIt)
        #expect(draft.rating == .lovedIt)
        draft.choose(.masterpiece)
        #expect(draft.rating == .masterpiece)
        draft.choose(.masterpiece)
        #expect(draft.rating == nil)
    }

    @Test func theCrossRemovesTheDateAndAddDateRestoresToday() {
        let values = Self.record {
            $0.isDiscovered = true
            $0.discoveryDay = LocalDay(iso: "2026-12-18")
        }
        var draft = DiscoveryDraft(values: values, now: Self.now, timeZone: Self.paris)
        draft.removeDate()
        #expect(draft.details(in: Self.paris).day == nil)
        draft.addDate(now: Self.now)
        #expect(draft.details(in: Self.paris).day == LocalDay(iso: "2026-12-22"))
    }

    @Test func aSecondTapOnAFavouriteMovementRemovesIt() throws {
        let work = try #require(try Catalogue.bundled().work(id: "23310"))
        let romanze = FavouriteMovement(musicbrainzID: work.movements[1].musicbrainzID, title: "II. Romanze")
        let values = Self.record { $0.favouriteMovements = [romanze] }
        var draft = DiscoveryDraft(values: values, now: Self.now, timeZone: Self.paris)
        #expect(draft.isFavourite(romanze))
        let movements = DiscoveryDraft.movements(of: work, values: values)
        #expect(movements.map(\.title) == ["I. Allegro", "II. Romanze", "III. Rondo. Allegro assai"])
        draft.toggleFavourite(movements[0])
        draft.toggleFavourite(romanze)
        #expect(draft.details(in: Self.paris).favouriteMovements == [movements[0]])
        draft.toggleFavourite(movements[0])
        #expect(draft.details(in: Self.paris).favouriteMovements == [])
    }

    @Test func theDraftKeepsAStoredFavouriteThatIsNoLongerListed() throws {
        let work = try #require(try Catalogue.bundled().work(id: "23310"))
        let kept = FavouriteMovement(musicbrainzID: nil, title: "Cadenza")
        let movements = DiscoveryDraft.movements(of: work, values: Self.record { $0.favouriteMovements = [kept] })
        #expect(movements.count == 4)
        #expect(movements.last == kept)
    }
}
