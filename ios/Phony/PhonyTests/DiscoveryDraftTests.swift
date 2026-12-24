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

    private static func dated(_ iso: String) -> WorkRecordValues {
        record {
            $0.isDiscovered = true
            $0.discoveryDay = LocalDay(iso: iso)
        }
    }

    @Test func aFutureDateCannotBeChosen() {
        var draft = DiscoveryDraft(values: nil, now: Self.now, timeZone: Self.paris)
        draft.choose(Self.now + 3 * 86_400, now: Self.now)
        #expect(draft.details(in: Self.paris).day == LocalDay(iso: "2026-12-22"))
        draft.choose(Self.now - 3 * 86_400, now: Self.now)
        #expect(draft.details(in: Self.paris).day == LocalDay(iso: "2026-12-19"))
    }

    @Test func aFutureDateAlreadyStoredIsKept() {
        let initial = DiscoveryDraft(values: Self.dated("2027-03-05"), now: Self.now, timeZone: Self.paris)
        var draft = initial
        #expect(draft.details(in: Self.paris).day == LocalDay(iso: "2027-03-05"))
        draft.choose(.lovedIt)
        #expect(draft.details(in: Self.paris).day == LocalDay(iso: "2027-03-05"))
        #expect(!initial.hasChanges(since: initial, in: Self.paris))
    }

    @Test(
        arguments: [
            { $0.choose(.lovedIt) }, { $0.removeDate() }, { $0.note = "Stormy." }, { $0.heardLive = true },
            { $0.choose(Self.now - 86_400, now: Self.now) },
            { $0.toggleFavourite(FavouriteMovement(musicbrainzID: nil, title: "Cadenza")) },
        ] as [@Sendable (inout DiscoveryDraft) -> Void])
    func everyFieldCountsAsAChange(change: @Sendable (inout DiscoveryDraft) -> Void) {
        let initial = DiscoveryDraft(values: nil, now: Self.now, timeZone: Self.paris)
        var draft = initial
        #expect(!draft.hasChanges(since: initial, in: Self.paris))
        change(&draft)
        #expect(draft.hasChanges(since: initial, in: Self.paris))
    }

    @Test func aChangeTakenBackIsNoChange() {
        let first = FavouriteMovement(musicbrainzID: nil, title: "I. Allegro")
        let second = FavouriteMovement(musicbrainzID: nil, title: "II. Romanze")
        let values = Self.record {
            $0.isDiscovered = true
            $0.discoveryDay = LocalDay(iso: "2026-12-22")
            $0.note = "Stormy."
            $0.favouriteMovements = [first, second]
        }
        let initial = DiscoveryDraft(values: values, now: Self.now, timeZone: Self.paris)
        var draft = initial
        draft.choose(.lovedIt)
        draft.choose(.lovedIt)
        draft.removeDate()
        draft.addDate(now: Self.now)
        draft.note = "Stormy.\n"
        draft.toggleFavourite(first)
        draft.toggleFavourite(first)
        #expect(!draft.hasChanges(since: initial, in: Self.paris))
    }
}
