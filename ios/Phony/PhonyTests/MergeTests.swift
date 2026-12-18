import Foundation
import Testing

@testable import Phony

struct MergeTests {
    static let allegro = FavouriteMovement(musicbrainzID: "4e8527ba-caa3-3162-9f52-8028570d5f28", title: "I. Allegro")
    static let romanze = FavouriteMovement(musicbrainzID: "62f79f13-47d6-3715-aa73-aae931662b9c", title: "II. Romanze")
    static let label = FavouriteMovement(musicbrainzID: nil, title: "II — Andante")

    static func values(_ recordID: String, created: TimeInterval, modified: TimeInterval) -> WorkRecordValues {
        WorkRecordValues(
            recordID: recordID, workID: "23310", createdAt: Date(timeIntervalSince1970: created),
            modifiedAt: Date(timeIntervalSince1970: modified)
        )
    }

    @Test func keepsTheOlderRecordAndDeletesTheOther() throws {
        let older = Self.values("b", created: 10, modified: 50)
        let newer = Self.values("a", created: 20, modified: 30)
        let merged = try #require(WorkRecordMerge.merge([newer, older]))
        #expect(merged.kept.recordID == "b")
        #expect(merged.kept.createdAt == older.createdAt)
        #expect(merged.kept.modifiedAt == older.modifiedAt)
        #expect(merged.deletedRecordIDs == ["a"])
    }

    @Test func takesRatingAndNoteFromTheMoreRecentlyModifiedRecord() throws {
        var older = Self.values("a", created: 10, modified: 20)
        older.rating = .enjoyedIt
        older.note = "First impression"
        var newer = Self.values("b", created: 30, modified: 40)
        newer.rating = .masterpiece
        newer.note = "Heard again"
        let kept = try #require(WorkRecordMerge.merge([older, newer])).kept
        #expect(kept.rating == .masterpiece)
        #expect(kept.note == "Heard again\n\nFirst impression")
        #expect(kept.modifiedAt == newer.modifiedAt)
    }

    @Test func theOlderRecordWinsWhenItWasModifiedLast() throws {
        var older = Self.values("a", created: 10, modified: 90)
        older.rating = .lovedIt
        older.note = "Edited later"
        var newer = Self.values("b", created: 30, modified: 40)
        newer.rating = .notForMe
        newer.note = "Other device"
        let kept = try #require(WorkRecordMerge.merge([newer, older])).kept
        #expect(kept.rating == .lovedIt)
        #expect(kept.note == "Edited later\n\nOther device")
    }

    @Test func keepsTheOtherRatingWhenTheRecentOneHasNone() throws {
        var older = Self.values("a", created: 10, modified: 20)
        older.rating = .lovedIt
        let newer = Self.values("b", created: 30, modified: 40)
        #expect(try #require(WorkRecordMerge.merge([older, newer])).kept.rating == .lovedIt)
    }

    @Test func doesNotRepeatIdenticalNotesAndKeepsASingleOne() throws {
        var older = Self.values("a", created: 10, modified: 20)
        var newer = Self.values("b", created: 30, modified: 40)
        older.note = "Same"
        newer.note = "Same"
        #expect(try #require(WorkRecordMerge.merge([older, newer])).kept.note == "Same")
        newer.note = nil
        #expect(try #require(WorkRecordMerge.merge([older, newer])).kept.note == "Same")
    }

    @Test func flagsAreTrueWhenEitherRecordHasThem() throws {
        var older = Self.values("a", created: 10, modified: 20)
        older.isToListen = true
        var newer = Self.values("b", created: 30, modified: 40)
        newer.heardLive = true
        newer.isDiscovered = true
        let kept = try #require(WorkRecordMerge.merge([older, newer])).kept
        #expect(kept.isToListen)
        #expect(kept.heardLive)
        #expect(kept.isDiscovered)
    }

    @Test func aDiscoveredRecordIsNeverLost() throws {
        var older = Self.values("a", created: 10, modified: 90)
        older.isToListen = true
        var newer = Self.values("b", created: 30, modified: 40)
        newer.isDiscovered = true
        newer.discoveryDay = LocalDay(iso: "2026-12-01")
        let kept = try #require(WorkRecordMerge.merge([older, newer])).kept
        #expect(kept.recordID == "a")
        #expect(kept.isDiscovered)
        #expect(kept.discoveryDay == LocalDay(iso: "2026-12-01"))
    }

    @Test func keepsTheEarlierDiscoveryDate() throws {
        var older = Self.values("a", created: 10, modified: 20)
        older.discoveryDay = LocalDay(iso: "2026-12-10")
        var newer = Self.values("b", created: 30, modified: 40)
        newer.discoveryDay = LocalDay(iso: "2026-11-30")
        #expect(try #require(WorkRecordMerge.merge([older, newer])).kept.discoveryDay == LocalDay(iso: "2026-11-30"))
    }

    @Test func unitesFavouriteMovementsByMusicBrainzIDOrLabel() throws {
        var older = Self.values("a", created: 10, modified: 20)
        older.favouriteMovements = [Self.allegro, Self.label]
        var newer = Self.values("b", created: 30, modified: 40)
        let renamed = FavouriteMovement(musicbrainzID: Self.allegro.musicbrainzID, title: "Allegro")
        newer.favouriteMovements = [Self.romanze, renamed, Self.label]
        let kept = try #require(WorkRecordMerge.merge([older, newer])).kept
        #expect(kept.favouriteMovements == [Self.allegro, Self.label, Self.romanze])
    }

    @Test func mergesThreeRecordsTheSameWayInAnyOrder() throws {
        var first = Self.values("a", created: 10, modified: 20)
        first.note = "One"
        var second = Self.values("b", created: 11, modified: 60)
        second.note = "Two"
        second.rating = .enjoyedIt
        var third = Self.values("c", created: 12, modified: 40)
        third.note = "Three"
        third.isDiscovered = true
        let merged = try #require(WorkRecordMerge.merge([first, second, third]))
        #expect(merged.kept.recordID == "a")
        #expect(merged.deletedRecordIDs == ["b", "c"])
        #expect(merged.kept.rating == .enjoyedIt)
        #expect(merged.kept.note == "Two\n\nThree\n\nOne")
        #expect(merged.kept.isDiscovered)
        #expect(merged == WorkRecordMerge.merge([third, first, second]))
        #expect(merged == WorkRecordMerge.merge([second, third, first]))
    }

    @Test func equalCreationDatesAreSettledByRecordID() throws {
        let left = Self.values("a", created: 10, modified: 20)
        let right = Self.values("b", created: 10, modified: 20)
        #expect(try #require(WorkRecordMerge.merge([right, left])).kept.recordID == "a")
        #expect(WorkRecordMerge.merge([]) == nil)
    }
}

struct TopComposersTests {
    static func slot(_ composerID: String, _ position: Int, _ modified: TimeInterval) -> TopComposerSlot {
        TopComposerSlot(composerID: composerID, position: position, modifiedAt: Date(timeIntervalSince1970: modified))
    }

    @Test func ordersByPosition() {
        let slots = [Self.slot("87", 2, 5), Self.slot("196", 0, 5), Self.slot("67", 1, 5)]
        #expect(TopComposers.resolve(slots) == ["196", "67", "87"])
    }

    @Test func theLatestSelectionReplacesAnOlderOne() {
        let older = [Self.slot("196", 0, 5), Self.slot("87", 1, 5), Self.slot("67", 2, 5), Self.slot("79", 3, 5)]
        let newer = [Self.slot("57", 0, 9), Self.slot("196", 1, 9)]
        #expect(TopComposers.resolve(older + newer) == ["57", "196"])
        #expect(TopComposers.resolve([]) == [])
    }

    @Test func keepsFourDistinctComposersAtMost() {
        #expect(TopComposers.normalised(["196", "87", "196", "", "67", "79", "57"]) == ["196", "87", "67", "79"])
    }
}

struct RedirectsTests {
    @Test func followsAChainAndStopsOnACycle() {
        #expect(Redirects.target(of: "10031", in: ["10031": "9754"]) == "9754")
        #expect(Redirects.target(of: "9754", in: ["10031": "9754"]) == nil)
        #expect(Redirects.target(of: "10031", in: ["10031": "9754", "9754": "5113"]) == "5113")
        #expect(Redirects.target(of: "10031", in: ["10031": "9754", "9754": "10031"]) == "9754")
    }
}

struct LocalDayTests {
    @Test func usesTheLocalCalendarDay() throws {
        let moment = try #require(ISO8601DateFormatter().date(from: "2026-12-18T23:30:00Z"))
        let paris = try #require(TimeZone(identifier: "Europe/Paris"))
        let honolulu = try #require(TimeZone(identifier: "Pacific/Honolulu"))
        #expect(LocalDay(date: moment, timeZone: paris).iso == "2026-12-19")
        #expect(LocalDay(date: moment, timeZone: .gmt).iso == "2026-12-18")
        #expect(LocalDay(date: moment, timeZone: honolulu).iso == "2026-12-18")
    }

    @Test(arguments: ["2026-02-30", "2026-1-05", "abcd-ef-gh", "2026-12-18T00:00:00Z", "", "２０２６-12-18"])
    func refusesWhatIsNotACalendarDay(text: String) {
        #expect(LocalDay(iso: text) == nil)
    }

    @Test func roundTripsThroughADate() throws {
        let paris = try #require(TimeZone(identifier: "Europe/Paris"))
        let day = try #require(LocalDay(iso: "2026-03-29"))
        #expect(LocalDay(date: try #require(day.date(in: paris)), timeZone: paris) == day)
        #expect(try #require(LocalDay(iso: "2026-11-30")) > day)
        #expect(try #require(LocalDay(iso: "2025-12-31")) < day)
    }
}
