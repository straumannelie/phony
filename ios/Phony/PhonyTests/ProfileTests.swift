import Foundation
import SwiftData
import Testing

@testable import Phony

struct ProfileTests {
    let fixture: Fixture
    var store: PersonalStore { fixture.store }

    init() throws {
        fixture = try Fixture()
    }

    private func profiles() throws -> [Profile] {
        try fixture.context.fetch(FetchDescriptor<Profile>())
    }

    @Test func thereIsNoProfileUntilSomethingIsSet() throws {
        #expect(try store.profile() == nil)
        try store.setGivenName("   ")
        #expect(try profiles().isEmpty)
    }

    @Test func theGivenNameIsTrimmedAndDatedWhenItChanges() throws {
        try store.setGivenName("  Elie \n")
        let named = fixture.clock.now
        let first = try #require(try store.profile())
        #expect(!first.recordID.isEmpty)
        #expect(
            first
                == ProfileValues(
                    recordID: first.recordID, createdAt: named, givenName: "Elie", onboardedAt: nil, modifiedAt: named))
        fixture.clock.advance()
        try store.setGivenName("Elie")
        #expect(try store.profile() == first)
        fixture.clock.advance()
        try store.setGivenName("")
        let cleared = try #require(try store.profile())
        #expect(cleared.recordID == first.recordID)
        #expect(cleared.createdAt == named)
        #expect(cleared.givenName == nil)
        #expect(cleared.modifiedAt == fixture.clock.now)
        #expect(try profiles().count == 1)
    }

    @Test func onboardingIsRecordedOnceWithoutTouchingTheName() throws {
        try store.markOnboarded()
        let onboarded = fixture.clock.now
        fixture.clock.advance()
        try store.markOnboarded()
        let profile = try #require(try store.profile())
        #expect(profile.onboardedAt == onboarded)
        #expect(profile.modifiedAt == ProfileValues.neverModified)
        #expect(profile.givenName == nil)
    }

    @Test(arguments: [false, true])
    func theOldestProfileIsKeptWithTheMostRecentNameInAnyInsertionOrder(isReversed: Bool) throws {
        let base = fixture.clock.now
        let profiles = [
            ProfileValues(
                recordID: "c", createdAt: base + 5, givenName: "Elie", onboardedAt: base + 100, modifiedAt: base + 10),
            ProfileValues(recordID: "a", createdAt: base, onboardedAt: base + 50),
            ProfileValues(recordID: "b", createdAt: base, givenName: "Élie", modifiedAt: base + 20),
        ]
        for values in isReversed ? profiles.reversed() : profiles {
            fixture.context.insert(Profile(values: values))
            try fixture.context.save()
        }
        try store.reconcile(redirects: [:])
        let expected = ProfileValues(
            recordID: "a", createdAt: base, givenName: "Élie", onboardedAt: base + 50, modifiedAt: base + 20)
        #expect(try self.profiles().map(\.values) == [expected])
    }

    @Test func theDateOfAnUntouchedProfileIsOlderThanAnyWelcomeAnswer() {
        #expect(ProfileValues.neverModified < Welcome.yielding(Date(timeIntervalSince1970: 1_797_000_000)))
        #expect(ProfileValues.neverModified.ISO8601Format() == "1900-01-01T00:00:00Z")
    }

    @Test func aSkippedOnboardingOnAnotherDeviceDoesNotEraseTheName() throws {
        let now = fixture.clock.now
        let named = ProfileValues(recordID: "a", createdAt: now, givenName: "Elie", modifiedAt: now)
        let skipped = ProfileValues(recordID: "b", createdAt: now + 60, onboardedAt: now + 60)
        let merged = try #require(ProfileMerge.merge([skipped, named]))
        #expect(merged.givenName == "Elie")
        #expect(merged.onboardedAt == skipped.onboardedAt)
    }

    @Test func theExportCarriesTheProfileOnlyWhenThereIsOne() throws {
        #expect(try store.export(catalogue: fixture.catalogue).profile == nil)
        try store.setGivenName("Elie")
        try store.markOnboarded()
        let export = try store.export(catalogue: fixture.catalogue)
        let stored = try #require(try store.profile())
        #expect(
            export.profile
                == PersonalExport.ProfileEntry(
                    recordID: stored.recordID, createdAt: fixture.clock.now, givenName: "Elie",
                    onboardedAt: fixture.clock.now))
        let root = try #require(try JSONSerialization.jsonObject(with: export.json()) as? [String: Any])
        let profile = try #require(root["profile"] as? [String: Any])
        #expect(profile["given_name"] as? String == "Elie")
        #expect(profile["record_id"] as? String == stored.recordID)
        #expect(profile["created_at"] as? String == "2026-12-11T14:40:00Z")
        #expect(try PersonalExport.decode(export.json()) == export)
    }
}
