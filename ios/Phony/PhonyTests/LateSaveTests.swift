import Foundation
import SwiftData
import Testing

@testable import Phony

struct LateSaveTests {
    static let concerto = "23310"
    static let allegro = FavouriteMovement(musicbrainzID: "4e8527ba-caa3-3162-9f52-8028570d5f28", title: "I. Allegro")
    static let romanze = FavouriteMovement(musicbrainzID: nil, title: "II. Romanze")
    static let rondo = FavouriteMovement(musicbrainzID: nil, title: "III. Rondo")
    let fixture: Fixture
    var store: PersonalStore { fixture.store }

    init() throws {
        fixture = try Fixture()
    }

    private func opening() throws -> DiscoveryDraft {
        DiscoveryDraft(values: try store.values(for: Self.concerto), now: fixture.clock.now, timeZone: .gmt)
    }

    private func save(_ draft: DiscoveryDraft, since opening: DiscoveryDraft) throws -> WorkRecordValues {
        fixture.clock.advance()
        try store.saveDiscovery(
            workID: Self.concerto, details: draft.details(in: .gmt), since: opening.details(in: .gmt))
        return try #require(try store.values(for: Self.concerto))
    }

    private func arrive(_ details: DiscoveryDetails) throws {
        fixture.clock.advance()
        try store.saveDiscovery(workID: Self.concerto, details: details)
    }

    private static let arrived = DiscoveryDetails(
        day: LocalDay(iso: "2026-12-01"), rating: .masterpiece, note: "Stormy.", heardLive: true,
        favouriteMovements: [allegro])

    @Test func aDiscoveryThatArrivedWhileAddingIsNotErased() throws {
        let opening = try opening()
        try arrive(Self.arrived)
        let before = try #require(try store.values(for: Self.concerto))
        #expect(try save(opening, since: opening) == before)

        var draft = opening
        draft.rating = .lovedIt
        draft.toggleFavourite(Self.romanze)
        let saved = try save(draft, since: opening)
        #expect(saved.rating == .lovedIt)
        #expect(saved.discoveryDay == LocalDay(iso: "2026-12-01"))
        #expect(saved.note == "Stormy.")
        #expect(saved.heardLive)
        #expect(saved.favouriteMovements == [Self.allegro, Self.romanze])
        #expect(saved.discoveredAt == before.discoveredAt)
    }

    @Test func onlyTheFieldsChangedSinceTheOpeningAreWritten() throws {
        try arrive(DiscoveryDetails(rating: .enjoyedIt, note: "First.", favouriteMovements: [Self.allegro]))
        let opening = try opening()
        try arrive(
            DiscoveryDetails(
                day: LocalDay(iso: "2026-12-01"), rating: .masterpiece, note: "Second.", heardLive: true,
                favouriteMovements: [Self.allegro, Self.romanze]))
        let masterpieceAt = fixture.clock.now

        var draft = opening
        draft.toggleFavourite(Self.allegro)
        draft.toggleFavourite(Self.rondo)
        let saved = try save(draft, since: opening)
        #expect(saved.discoveryDay == LocalDay(iso: "2026-12-01"))
        #expect(saved.rating == .masterpiece)
        #expect(saved.masterpieceAt == masterpieceAt)
        #expect(saved.note == "Second.")
        #expect(saved.heardLive)
        #expect(saved.favouriteMovements == [Self.romanze, Self.rondo])
    }

    nonisolated private static let notes: [(base: String?, stored: String?, mine: String, expected: String?)] = [
        ("Base.", "Base.", "Mine.", "Mine."),
        ("Base.", "Theirs.", " Base.\n", "Theirs."),
        ("Base.", "Theirs.", "Mine.", "Mine.\n\nTheirs."),
        ("Base.", "Same.", "Same.", "Same."),
        ("Base.", "Theirs.", "", "Theirs."),
        ("Base.", "Base.", "", nil),
        ("Base.", nil, "Mine.", "Mine."),
        (nil, "Theirs.", "Mine.", "Mine.\n\nTheirs."),
    ]

    @Test(arguments: notes)
    func aNoteChangedOnBothSidesKeepsBothTexts(base: String?, stored: String?, mine: String, expected: String?) throws {
        try arrive(DiscoveryDetails(note: base))
        let opening = try opening()
        try arrive(DiscoveryDetails(note: stored))
        var draft = opening
        draft.note = mine
        #expect(try save(draft, since: opening).note == expected)
    }

    @Test func aNewDiscoveryIsSavedInFullAndKeepsTheFavouritesThatArrived() throws {
        let opening = try opening()
        try store.setFavourite(true, movement: Self.allegro, workID: Self.concerto)
        var draft = opening
        draft.note = "Stormy."
        let saved = try save(draft, since: opening)
        #expect(saved.discoveryDay == LocalDay(date: opening.date, timeZone: .gmt))
        #expect(saved.note == "Stormy.")
        #expect(saved.favouriteMovements == [Self.allegro])
    }

    @Test func aSelectionThatChangedIsReloadedInsteadOfReplaced() throws {
        let services = AppServices(catalogue: fixture.catalogue, store: store)
        var draft = TopComposersDraft()
        draft.composers = services.composers(ids: ["196"])
        try store.setTopComposers(["145", "79"])
        let save = { (store: PersonalStore, draft: TopComposersDraft) in
            try store.setTopComposers(draft.composers.map(\.id), replacing: draft.storedIDs)
        }

        #expect(services.saveTopComposers(&draft, save) == .reloaded)
        #expect(try store.topComposerIDs() == ["145", "79"])
        #expect(draft.composers.map(\.id) == ["145", "79"])

        draft.composers.append(contentsOf: services.composers(ids: ["196"]))
        #expect(services.saveTopComposers(&draft, save) == .saved)
        #expect(try store.topComposerIDs() == ["145", "79", "196"])
    }

    @Test func theWelcomeReloadsASelectionThatChangedAndStaysOpen() throws {
        let services = AppServices(catalogue: fixture.catalogue, store: store)
        var draft = TopComposersDraft()
        draft.receive(storedIDs: ["145"], composers: services.composers(ids: ["145"]))
        draft.composers.append(contentsOf: services.composers(ids: ["196"]))
        try store.setTopComposers(["145", "79"])
        let finish = { (store: PersonalStore, draft: TopComposersDraft) in
            try store.completeWelcome(
                givenName: "Elie", topComposers: draft.composers.map(\.id), replacing: draft.storedIDs)
        }

        #expect(services.saveTopComposers(&draft, finish) == .reloaded)
        #expect(try store.profile() == nil)
        #expect(try store.topComposerIDs() == ["145", "79"])
        #expect(draft.composers.map(\.id) == ["145", "79"])

        #expect(services.saveTopComposers(&draft, finish) == .saved)
        #expect(try store.profile()?.givenName == "Elie")
        #expect(try store.topComposerIDs() == ["145", "79"])
    }
}
