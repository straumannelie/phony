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
        #expect(try store.profile() == .empty)
        try store.setGivenName("   ")
        #expect(try profiles().isEmpty)
    }

    @Test func theGivenNameIsTrimmedAndDatedWhenItChanges() throws {
        try store.setGivenName("  Elie \n")
        let named = fixture.clock.now
        #expect(try store.profile() == ProfileValues(givenName: "Elie", onboardedAt: nil, modifiedAt: named))
        fixture.clock.advance()
        try store.setGivenName("Elie")
        #expect(try store.profile().modifiedAt == named)
        fixture.clock.advance()
        try store.setGivenName("")
        #expect(try store.profile().givenName == nil)
        #expect(try store.profile().modifiedAt == fixture.clock.now)
        #expect(try profiles().count == 1)
    }

    @Test func onboardingIsRecordedOnceWithoutTouchingTheName() throws {
        try store.markOnboarded()
        let onboarded = fixture.clock.now
        fixture.clock.advance()
        try store.markOnboarded()
        let profile = try store.profile()
        #expect(profile.onboardedAt == onboarded)
        #expect(profile.modifiedAt == .distantPast)
        #expect(profile.givenName == nil)
    }

    @Test func theMostRecentNameWinsAndTheEarliestOnboardingIsKept() throws {
        let base = fixture.clock.now
        fixture.context.insert(
            Profile(values: ProfileValues(givenName: "Elie", onboardedAt: base + 100, modifiedAt: base + 10))
        )
        fixture.context.insert(
            Profile(values: ProfileValues(givenName: nil, onboardedAt: base + 50, modifiedAt: .distantPast))
        )
        fixture.context.insert(
            Profile(values: ProfileValues(givenName: "Élie", onboardedAt: nil, modifiedAt: base + 20))
        )
        try fixture.context.save()
        try store.reconcile(redirects: [:])
        let stored = try profiles()
        #expect(stored.count == 1)
        #expect(stored.first?.values == ProfileValues(givenName: "Élie", onboardedAt: base + 50, modifiedAt: base + 20))
    }

    @Test func aSkippedOnboardingOnAnotherDeviceDoesNotEraseTheName() throws {
        let named = ProfileValues(givenName: "Elie", onboardedAt: nil, modifiedAt: fixture.clock.now)
        let skipped = ProfileValues(givenName: nil, onboardedAt: fixture.clock.now + 60, modifiedAt: .distantPast)
        let merged = try #require(ProfileMerge.merge([skipped, named]))
        #expect(merged.givenName == "Elie")
        #expect(merged.onboardedAt == skipped.onboardedAt)
    }

    @Test func theExportCarriesTheProfileOnlyWhenThereIsOne() throws {
        #expect(try store.export(catalogue: fixture.catalogue).profile == nil)
        try store.setGivenName("Elie")
        try store.markOnboarded()
        let export = try store.export(catalogue: fixture.catalogue)
        #expect(export.profile == PersonalExport.ProfileEntry(givenName: "Elie", onboardedAt: fixture.clock.now))
        let root = try #require(try JSONSerialization.jsonObject(with: export.json()) as? [String: Any])
        let profile = try #require(root["profile"] as? [String: Any])
        #expect(profile["given_name"] as? String == "Elie")
        #expect(try PersonalExport.decode(export.json()) == export)
    }
}
