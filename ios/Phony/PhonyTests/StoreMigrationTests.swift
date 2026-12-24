import Foundation
import SwiftData
import Testing

@testable import Phony

enum StoreVersion1 {
    @Model
    final class WorkRecord {
        var recordID: String = ""
        var workID: String = ""
        var createdAt: Date = Date.distantPast
        var modifiedAt: Date = Date.distantPast
        var isDiscovered: Bool = false
        var discoveryDay: String?
        var rating: Int?
        var note: String?
        var heardLive: Bool = false
        var isToListen: Bool = false
        var favouriteMovementsData: Data?

        init(recordID: String, workID: String, createdAt: Date) {
            self.recordID = recordID
            self.workID = workID
            self.createdAt = createdAt
            modifiedAt = createdAt
        }
    }

    @Model
    final class TopComposerEntry {
        var composerID: String = ""
        var position: Int = 0
        var modifiedAt: Date = Date.distantPast

        init(composerID: String, position: Int, modifiedAt: Date) {
            self.composerID = composerID
            self.position = position
            self.modifiedAt = modifiedAt
        }
    }

    @Model
    final class DailyDiscovery {
        var recordID: String = ""
        var day: String = ""
        var workID: String = ""
        var composerID: String = ""
        var createdAt: Date = Date.distantPast

        init(recordID: String, day: String, workID: String, composerID: String, createdAt: Date) {
            self.recordID = recordID
            self.day = day
            self.workID = workID
            self.composerID = composerID
            self.createdAt = createdAt
        }
    }
}

struct StoreMigrationTests {
    static let concerto = "23310"
    static let boleroID = "5044"
    static let created = Date(timeIntervalSince1970: 1_797_000_000)
    static let allegro = FavouriteMovement(musicbrainzID: "4e8527ba-caa3-3162-9f52-8028570d5f28", title: "I. Allegro")

    private static func writeVersion1Store(at url: URL) throws {
        let schema = Schema([
            StoreVersion1.WorkRecord.self, StoreVersion1.TopComposerEntry.self, StoreVersion1.DailyDiscovery.self,
        ])
        let container = try ModelContainer(
            for: schema, configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)]
        )
        let context = ModelContext(container)
        let discovered = StoreVersion1.WorkRecord(recordID: "record-a", workID: concerto, createdAt: created)
        discovered.modifiedAt = created + 120
        discovered.isDiscovered = true
        discovered.discoveryDay = "2026-12-18"
        discovered.rating = Rating.masterpiece.rawValue
        discovered.note = "Stormy and operatic."
        discovered.heardLive = true
        discovered.favouriteMovementsData = try JSONEncoder().encode([allegro])
        context.insert(discovered)
        let saved = StoreVersion1.WorkRecord(recordID: "record-b", workID: boleroID, createdAt: created + 60)
        saved.isToListen = true
        context.insert(saved)
        context.insert(StoreVersion1.TopComposerEntry(composerID: "145", position: 0, modifiedAt: created))
        context.insert(StoreVersion1.TopComposerEntry(composerID: "79", position: 1, modifiedAt: created))
        context.insert(
            StoreVersion1.DailyDiscovery(
                recordID: "daily-a", day: "2026-12-20", workID: concerto, composerID: "145", createdAt: created
            )
        )
        try context.save()
    }

    @Test(arguments: [true, false])
    func theWelcomeKeepsTheDiscoveriesAndTheTop4OfBuild01(isSkipped: Bool) throws {
        let folder = URL.temporaryDirectory.appending(path: "phony-welcome-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Phony.store")
        try Self.writeVersion1Store(at: url)

        let container = try PersonalStore.container(.file(url))
        let context = container.mainContext
        let catalogue = try Catalogue.bundled()
        let store = PersonalStore(context: context)
        #expect(try context.fetchCount(FetchDescriptor<Profile>()) == 0)
        let before = try store.export(catalogue: catalogue)

        var welcome = Welcome()
        let storedIDs = try store.topComposerIDs()
        welcome.top.receive(
            storedIDs: storedIDs, composers: try storedIDs.compactMap { try catalogue.composer(id: $0) })
        #expect(welcome.top.composers.map(\.id) == ["145", "79"])
        welcome.givenName = "Elie"
        welcome.leaveNamePage(keepingName: !isSkipped)
        try store.completeWelcome(
            givenName: welcome.keptName, topComposers: isSkipped ? nil : welcome.top.composers.map(\.id),
            replacing: welcome.top.storedIDs)

        let after = try store.export(catalogue: catalogue)
        #expect(after.works == before.works)
        #expect(after.works.count == 2)
        #expect(after.topComposers == before.topComposers)
        #expect(after.dailyDiscoveries == before.dailyDiscoveries)
        #expect(
            try context.fetch(FetchDescriptor<TopComposerEntry>()).allSatisfy { $0.modifiedAt == Self.created })
        #expect(try store.profile()?.givenName == (isSkipped ? nil : "Elie"))
        #expect(try store.profile()?.onboardedAt != nil)
        #expect(try context.fetchCount(FetchDescriptor<Profile>()) == 1)
    }

    @Test func changingTheDateOfABuild01DiscoveryKeepsTheDateItWasAdded() throws {
        let folder = URL.temporaryDirectory.appending(path: "phony-legacy-date-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Phony.store")
        try Self.writeVersion1Store(at: url)
        let container = try PersonalStore.container(.file(url))
        let store = PersonalStore(context: container.mainContext)

        let before = try #require(try store.values(for: Self.concerto))
        #expect(before.discoveredAt == nil)
        let added = try #require(before.effectiveDiscoveredAt(in: .current))
        let opening = DiscoveryDraft(values: before, now: .now, timeZone: .current)

        var draft = opening
        draft.note = "Stormy."
        try store.saveDiscovery(
            workID: Self.concerto, details: draft.details(in: .current), since: opening.details(in: .current))
        #expect(try store.values(for: Self.concerto)?.discoveredAt == nil)

        draft.date = Self.created - 400 * 86_400
        try store.saveDiscovery(
            workID: Self.concerto, details: draft.details(in: .current), since: opening.details(in: .current))
        let after = try #require(try store.values(for: Self.concerto))
        #expect(after.discoveryDay == LocalDay(date: draft.date, timeZone: .current))
        #expect(after.discoveredAt == added)
        #expect(after.effectiveDiscoveredAt(in: .current) == added)

        draft.removeDate()
        try store.saveDiscovery(
            workID: Self.concerto, details: draft.details(in: .current), since: opening.details(in: .current))
        #expect(try store.values(for: Self.concerto)?.discoveryDay == nil)
        #expect(try store.values(for: Self.concerto)?.discoveredAt == added)
    }

    @Test func aStoreWrittenWithTheVersion1ModelKeepsEverythingAfterTheMigration() throws {
        let folder = URL.temporaryDirectory.appending(path: "phony-migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Phony.store")
        try Self.writeVersion1Store(at: url)

        let container = try PersonalStore.container(.file(url))
        let store = PersonalStore(context: container.mainContext)

        let concerto = try #require(try store.values(for: Self.concerto))
        #expect(concerto.recordID == "record-a")
        #expect(concerto.createdAt == Self.created)
        #expect(concerto.modifiedAt == Self.created + 120)
        #expect(concerto.isDiscovered)
        #expect(concerto.discoveryDay == LocalDay(iso: "2026-12-18"))
        #expect(concerto.rating == .masterpiece)
        #expect(concerto.note == "Stormy and operatic.")
        #expect(concerto.heardLive)
        #expect(!concerto.isToListen)
        #expect(concerto.favouriteMovements == [Self.allegro])
        #expect(concerto.discoveredAt == nil)
        #expect(concerto.masterpieceAt == nil)
        #expect(concerto.toListenAddedAt == nil)
        let zurich = try #require(TimeZone(identifier: "Europe/Zurich"))
        #expect(concerto.effectiveDiscoveredAt(in: zurich) == Date(timeIntervalSince1970: 1_797_548_400))
        #expect(concerto.effectiveMasterpieceAt == Self.created)

        let bolero = try #require(try store.values(for: Self.boleroID))
        #expect(bolero.isToListen)
        #expect(!bolero.isDiscovered)
        #expect(bolero.effectiveToListenAddedAt == Self.created + 60)

        #expect(try store.topComposerIDs() == ["145", "79"])
        let dailies = try container.mainContext.fetch(FetchDescriptor<DailyDiscovery>())
        #expect(dailies.map(\.day) == ["2026-12-20"])
        #expect(dailies.map(\.workID) == [Self.concerto])
        #expect(try store.profile() == nil)

        try store.saveDiscovery(workID: Self.boleroID, details: DiscoveryDetails(rating: .lovedIt))
        try store.setGivenName("Elie")
        #expect(try store.values(for: Self.boleroID)?.discoveredAt != nil)
        #expect(try store.profile()?.givenName == "Elie")
    }
}
