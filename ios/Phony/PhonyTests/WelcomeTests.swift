import Foundation
import SwiftData
import Testing

@testable import Phony

struct WelcomeTests {
    let fixture: Fixture
    var store: PersonalStore { fixture.store }

    init() throws {
        fixture = try Fixture()
    }

    private func composer(_ id: String) throws -> Composer {
        try #require(try fixture.catalogue.composer(id: id))
    }

    private func profiles() throws -> [Profile] {
        try fixture.context.fetch(FetchDescriptor<Profile>())
    }

    @Test func skippingBothPagesOnlyRecordsThatTheWelcomeWasSeen() throws {
        try store.setTopComposers(["145", "79"])
        let selection = try fixture.context.fetch(FetchDescriptor<TopComposerEntry>()).map(\.modifiedAt)
        fixture.clock.advance()
        try store.completeWelcome(givenName: nil, topComposers: nil)
        let profile = try #require(try store.profile())
        #expect(!profile.recordID.isEmpty)
        #expect(
            profile
                == ProfileValues(
                    recordID: profile.recordID, createdAt: fixture.clock.now, onboardedAt: fixture.clock.now,
                    modifiedAt: ProfileValues.neverModified))
        #expect(try store.topComposerIDs() == ["145", "79"])
        #expect(try fixture.context.fetch(FetchDescriptor<TopComposerEntry>()).map(\.modifiedAt) == selection)
    }

    @Test func theAnswersAreSaved() throws {
        try store.completeWelcome(givenName: "  Elie ", topComposers: ["196", "57"])
        #expect(try store.profile()?.givenName == "Elie")
        #expect(try store.profile()?.onboardedAt == fixture.clock.now)
        #expect(try store.topComposerIDs() == ["196", "57"])
    }

    @Test func continuingWithTheStoredComposersLeavesThemUntouched() throws {
        try store.setTopComposers(["145", "79"])
        let chosen = fixture.clock.now
        fixture.clock.advance()
        try store.completeWelcome(givenName: nil, topComposers: ["145", "79"])
        #expect(
            try fixture.context.fetch(FetchDescriptor<TopComposerEntry>()).allSatisfy { $0.modifiedAt == chosen })
    }

    @Test func aChangeMadeToTheStoredComposersIsKept() throws {
        try store.setTopComposers(["145", "79"])
        fixture.clock.advance()
        try store.completeWelcome(givenName: nil, topComposers: ["79", "145", "196"])
        try store.reconcile(redirects: [:])
        #expect(try store.topComposerIDs() == ["79", "145", "196"])
    }

    @Test func nothingIsWrittenOnceAProfileHasArrived() throws {
        let now = fixture.clock.now
        let synced = ProfileValues(
            recordID: "synced", createdAt: now, givenName: "Elie", onboardedAt: now, modifiedAt: now)
        fixture.context.insert(Profile(values: synced))
        try store.setTopComposers(["145", "79"])
        fixture.clock.advance()
        try store.completeWelcome(givenName: "Someone", topComposers: ["196"])
        #expect(try profiles().map(\.values) == [synced])
        #expect(try store.topComposerIDs() == ["145", "79"])
    }

    @Test func dataSyncedAfterTheWelcomeWinsOverItsAnswers() throws {
        let earlier = fixture.clock.now
        fixture.clock.advance()
        try store.completeWelcome(givenName: "Someone", topComposers: ["196", "57"])
        let synced = ProfileValues(
            recordID: "synced", createdAt: earlier, givenName: "Elie", onboardedAt: earlier, modifiedAt: earlier)
        fixture.context.insert(Profile(values: synced))
        fixture.context.insert(TopComposerEntry(composerID: "145", position: 0, modifiedAt: earlier))
        fixture.context.insert(TopComposerEntry(composerID: "79", position: 1, modifiedAt: earlier))
        try fixture.context.save()
        try store.reconcile(redirects: [:])
        #expect(try profiles().map(\.values) == [synced])
        #expect(try store.topComposerIDs() == ["145", "79"])
    }

    @Test func aNameFromTheWelcomeSurvivesASkippedWelcomeOnAnotherDevice() throws {
        try store.completeWelcome(givenName: "Elie", topComposers: nil)
        fixture.context.insert(
            Profile(
                values: ProfileValues(
                    recordID: "skipped", createdAt: fixture.clock.now + 60, onboardedAt: fixture.clock.now + 60)))
        try fixture.context.save()
        try store.reconcile(redirects: [:])
        #expect(try store.profile()?.givenName == "Elie")
    }

    @Test func theStoredComposersArePrefilledAndReplaceADraftWhenTheyArriveLate() throws {
        var welcome = Welcome()
        welcome.givenName = "  "
        #expect(!welcome.canContinue)
        welcome.givenName = "Elie"
        #expect(welcome.canContinue)
        welcome.leaveNamePage(keepingName: false)
        #expect(welcome.keptName == nil)
        #expect(welcome.page == .composers)
        #expect(!welcome.canContinue)
        welcome.top.composers = [try composer("196")]
        #expect(welcome.canContinue)
        welcome.top.receive(storedIDs: [], composers: [])
        #expect(try welcome.top.composers == [composer("196")])
        let stored = [try composer("145"), try composer("79")]
        welcome.top.receive(storedIDs: ["145", "79"], composers: stored)
        #expect(welcome.top.composers == stored)
        welcome.top.composers.removeAll()
        welcome.top.receive(storedIDs: ["145", "79"], composers: stored)
        #expect(welcome.top.composers.isEmpty)
        #expect(welcome.canContinue)
    }
}
