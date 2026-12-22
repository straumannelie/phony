import Foundation
import Testing

@testable import Phony

nonisolated struct DiscoveryDraftTests {
    static let paris = TimeZone(identifier: "Europe/Paris")!
    static let now = Date(timeIntervalSince1970: 1_797_939_000)

    static func record(_ change: (inout WorkRecordValues) -> Void) -> WorkRecordValues {
        var values = WorkRecordValues(recordID: "record", workID: "23310", createdAt: now, modifiedAt: now)
        change(&values)
        return values
    }

    @Test(arguments: [nil, record { $0.isToListen = true }])
    func aNewDiscoveryIsDatedTodayByDefault(values: WorkRecordValues?) {
        let draft = DiscoveryDraft(values: values, now: Self.now, timeZone: Self.paris)
        #expect(draft.hasDate)
        #expect(draft.details(in: Self.paris) == DiscoveryDetails(day: LocalDay(iso: "2026-12-22"), note: ""))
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
                == DiscoveryDetails(day: nil, rating: .lovedIt, note: "Note", heardLive: true))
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
}
