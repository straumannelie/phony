import CoreData
import Foundation
import SwiftData

nonisolated struct DiscoveryDetails: Equatable, Sendable {
    var day: LocalDay?
    var rating: Rating?
    var note: String?
    var heardLive = false
    var favouriteMovements: [FavouriteMovement]?

    func rebased(from opening: DiscoveryDetails, onto stored: WorkRecordValues) -> DiscoveryDetails {
        var result = self
        if let favouriteMovements {
            let before = Set((opening.favouriteMovements ?? []).map(\.identity))
            let after = Set(favouriteMovements.map(\.identity))
            result.favouriteMovements = WorkRecordMerge.union(
                stored.favouriteMovements.filter { !before.contains($0.identity) || after.contains($0.identity) },
                favouriteMovements.filter { !before.contains($0.identity) })
        }
        guard stored.isDiscovered else { return result }
        if day == opening.day {
            result.day = stored.discoveryDay
        }
        if rating == opening.rating {
            result.rating = stored.rating
        }
        if heardLive == opening.heardLive {
            result.heardLive = stored.heardLive
        }
        if note?.trimmedOrNil == opening.note?.trimmedOrNil {
            result.note = stored.note
        } else if stored.note != opening.note?.trimmedOrNil {
            result.note = WorkRecordMerge.joined([note?.trimmedOrNil, stored.note])
        }
        return result
    }
}

nonisolated extension String {
    var trimmedOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

nonisolated enum Redirects {
    static func target(of workID: String, in redirects: [String: String]) -> String? {
        var visited: Set<String> = [workID]
        var current = workID
        while let next = redirects[current], visited.insert(next).inserted {
            current = next
        }
        return current == workID ? nil : current
    }
}

final class PersonalStore {
    enum Storage {
        case device
        case memory
        case file(URL)
    }

    private let context: ModelContext
    private let now: () -> Date

    init(context: ModelContext, now: @escaping () -> Date = Date.init) {
        self.context = context
        self.now = now
    }

    static let cloudKitContainerIdentifier = "iCloud.com.straumannelie.Phony"
    private static let models: [any PersistentModel.Type] = [
        WorkRecord.self, TopComposerEntry.self, DailyDiscovery.self, Profile.self,
    ]

    static func container(_ storage: Storage) throws -> ModelContainer {
        let schema = Schema(models)
        let configuration =
            switch storage {
            case .device: ModelConfiguration(schema: schema, cloudKitDatabase: .private(cloudKitContainerIdentifier))
            case .memory: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            case .file(let url): ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            }
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    #if DEBUG
        static func initializeCloudKitSchema() throws {
            guard let model = NSManagedObjectModel.makeManagedObjectModel(for: models) else {
                throw CloudKitSchemaError.noManagedObjectModel
            }
            let description = NSPersistentStoreDescription(
                url: URL.temporaryDirectory.appending(path: "phony-cloudkit-schema.store")
            )
            description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
                containerIdentifier: cloudKitContainerIdentifier
            )
            description.shouldAddStoreAsynchronously = false
            let container = NSPersistentCloudKitContainer(name: "PhonySchema", managedObjectModel: model)
            container.persistentStoreDescriptions = [description]
            var loadError: (any Error)?
            container.loadPersistentStores { _, error in loadError = error }
            if let loadError {
                throw loadError
            }
            try container.initializeCloudKitSchema()
            for store in container.persistentStoreCoordinator.persistentStores {
                try container.persistentStoreCoordinator.remove(store)
            }
        }

        enum CloudKitSchemaError: Error {
            case noManagedObjectModel
        }
    #endif

    func values(for workID: String) throws -> WorkRecordValues? {
        WorkRecordMerge.merge(try records(for: workID).map(\.values))?.kept
    }

    func saveDiscovery(workID: String, details: DiscoveryDetails, since opening: DiscoveryDetails? = nil) throws {
        try update(workID: workID) { values, moment in
            let details = opening.map { details.rebased(from: $0, onto: values) } ?? details
            if !values.isDiscovered {
                values.isToListen = false
                values.toListenAddedAt = nil
                values.discoveredAt = moment
            } else if values.discoveryDay != details.day {
                values.discoveredAt = values.effectiveDiscoveredAt(in: .current)
            }
            if details.rating != .masterpiece {
                values.masterpieceAt = nil
            } else if !values.isDiscovered || values.rating != .masterpiece {
                values.masterpieceAt = moment
            }
            values.isDiscovered = true
            values.discoveryDay = details.day
            values.rating = details.rating
            values.note = details.note?.trimmedOrNil
            values.heardLive = details.heardLive
            if let favourites = details.favouriteMovements {
                values.favouriteMovements = favourites
            }
        }
    }

    func removeDiscovery(workID: String) throws {
        try update(workID: workID) { values, _ in
            values.isDiscovered = false
            values.discoveredAt = nil
            values.discoveryDay = nil
            values.rating = nil
            values.masterpieceAt = nil
            values.note = nil
            values.heardLive = false
        }
    }

    func setToListen(_ isToListen: Bool, workID: String) throws {
        try update(workID: workID) { values, moment in
            if !isToListen {
                values.toListenAddedAt = nil
            } else if !values.isToListen {
                values.toListenAddedAt = moment
            }
            values.isToListen = isToListen
        }
    }

    func setFavourite(_ isFavourite: Bool, movement: FavouriteMovement, workID: String) throws {
        try update(workID: workID) { values, _ in
            values.favouriteMovements.removeAll { $0.identity == movement.identity }
            if isFavourite {
                values.favouriteMovements.append(movement)
            }
        }
    }

    func discardChanges() {
        context.rollback()
    }

    func discoveredWorkIDs() throws -> Set<String> {
        let discovered = try context.fetch(FetchDescriptor<WorkRecord>(predicate: #Predicate { $0.isDiscovered }))
        return Set(discovered.map(\.workID))
    }

    func topComposerIDs() throws -> [String] {
        TopComposers.resolve(try context.fetch(FetchDescriptor<TopComposerEntry>()).map(Self.slot))
    }

    @discardableResult
    func setTopComposers(_ composerIDs: [String], replacing shown: [String]? = nil) throws -> Bool {
        if let shown, try topComposerIDs() != shown {
            return false
        }
        try replaceTopComposers(composerIDs, at: now())
        try context.save()
        return true
    }

    private func replaceTopComposers(_ composerIDs: [String], at moment: Date) throws {
        for entry in try context.fetch(FetchDescriptor<TopComposerEntry>()) {
            context.delete(entry)
        }
        for (position, composerID) in TopComposers.normalised(composerIDs).enumerated() {
            context.insert(TopComposerEntry(composerID: composerID, position: position, modifiedAt: moment))
        }
    }

    func profile() throws -> ProfileValues? {
        try consolidateProfiles()?.values
    }

    func setGivenName(_ givenName: String?) throws {
        let cleaned = givenName?.trimmedOrNil
        try updateProfile { profile, moment in
            guard profile.givenName != cleaned else { return }
            profile.givenName = cleaned
            profile.modifiedAt = moment
        }
    }

    func markOnboarded() throws {
        try updateProfile { profile, moment in
            if profile.onboardedAt == nil {
                profile.onboardedAt = moment
            }
        }
    }

    @discardableResult
    func completeWelcome(givenName: String?, topComposers: [String]?, replacing shown: [String]? = nil) throws -> Bool {
        guard try context.fetchCount(FetchDescriptor<Profile>()) == 0 else { return true }
        let moment = now()
        let stored = try topComposerIDs()
        if let topComposers, TopComposers.normalised(topComposers) != stored {
            if let shown, shown != stored {
                return false
            }
            try replaceTopComposers(topComposers, at: stored.isEmpty ? Welcome.yielding(moment) : moment)
        }
        let name = givenName?.trimmedOrNil
        context.insert(
            Profile(
                values: ProfileValues(
                    recordID: UUID().uuidString, createdAt: moment, givenName: name, onboardedAt: moment,
                    modifiedAt: name == nil ? ProfileValues.neverModified : Welcome.yielding(moment))))
        try context.save()
        return true
    }

    func reconcile(redirects: [String: String]) throws {
        let records = try context.fetch(FetchDescriptor<WorkRecord>())
        for record in records {
            if let target = Redirects.target(of: record.workID, in: redirects) {
                record.workID = target
            }
        }
        for group in Dictionary(grouping: records, by: \.workID).values where group.count > 1 {
            consolidate(group)
        }
        let dailies = try context.fetch(FetchDescriptor<DailyDiscovery>())
        for daily in dailies {
            if let target = Redirects.target(of: daily.workID, in: redirects) {
                daily.workID = target
            }
        }
        for group in Dictionary(grouping: dailies, by: \.day).values where group.count > 1 {
            keepFirst(group)
        }
        let entries = try context.fetch(FetchDescriptor<TopComposerEntry>())
        var expected = TopComposers.resolve(entries.map(Self.slot))
        let latest = entries.map(\.modifiedAt).max()
        for entry in entries.sorted(by: { ($0.position, $0.composerID) < ($1.position, $1.composerID) }) {
            if entry.modifiedAt == latest, let index = expected.firstIndex(of: entry.composerID) {
                expected.remove(at: index)
            } else {
                context.delete(entry)
            }
        }
        try consolidateProfiles()
        if context.hasChanges {
            try context.save()
        }
    }

    func dailyDiscovery<Generator: RandomNumberGenerator>(
        on day: LocalDay,
        catalogue: Catalogue,
        using generator: inout Generator
    ) throws -> DailyPick? {
        let iso = day.iso
        let stored = try context.fetch(FetchDescriptor<DailyDiscovery>(predicate: #Predicate { $0.day == iso }))
        if let kept = keepFirst(stored) {
            if context.hasChanges {
                try context.save()
            }
            return DailyPick(composerID: kept.composerID, workID: kept.workID)
        }
        let discovered = try discoveredWorkIDs()
        let pick = try DailyDiscoveryPicker.pick(
            composerIDs: try catalogue.priorityComposerIDs(),
            undiscoveredWorkIDs: { try catalogue.workIDs(composerID: $0).filter { !discovered.contains($0) } },
            essentialWorkIDs: { try catalogue.essentialWorkIDs(composerID: $0) },
            using: &generator
        )
        guard let pick else { return nil }
        context.insert(
            DailyDiscovery(
                recordID: UUID().uuidString, day: day, workID: pick.workID, composerID: pick.composerID,
                createdAt: now()
            )
        )
        try context.save()
        return pick
    }

    func export(catalogue: Catalogue) throws -> PersonalExport {
        let grouped = Dictionary(grouping: try context.fetch(FetchDescriptor<WorkRecord>()).map(\.values), by: \.workID)
        let works = try grouped.values.compactMap { WorkRecordMerge.merge($0)?.kept }
            .sorted(by: WorkRecordMerge.isOlder)
            .map { values in
                let summary = try catalogue.summary(id: values.workID)
                return PersonalExport.WorkEntry(
                    workID: values.workID,
                    composer: summary?.composerName,
                    title: summary?.title,
                    discovered: values.isDiscovered,
                    discoveryDate: values.discoveryDay,
                    rating: values.rating?.rawValue,
                    note: values.note,
                    heardLive: values.heardLive,
                    toListen: values.isToListen,
                    favouriteMovements: values.favouriteMovements,
                    createdAt: values.createdAt,
                    modifiedAt: values.modifiedAt,
                    discoveredAt: values.discoveredAt,
                    masterpieceAt: values.masterpieceAt,
                    toListenAddedAt: values.toListenAddedAt
                )
            }
        let topComposers = try topComposerIDs().map {
            PersonalExport.TopComposer(composerID: $0, name: try catalogue.composer(id: $0)?.name)
        }
        let dailies = Dictionary(grouping: try context.fetch(FetchDescriptor<DailyDiscovery>()), by: \.day)
            .values.compactMap { $0.min(by: Self.isEarlier) }
            .compactMap { daily in
                LocalDay(iso: daily.day).map {
                    PersonalExport.DailyEntry(day: $0, workID: daily.workID, composerID: daily.composerID)
                }
            }
            .sorted { $0.day < $1.day }
        return PersonalExport(
            format: PersonalExport.currentFormat,
            exportedAt: now(),
            catalogueContentDigest: catalogue.contentDigest,
            works: works,
            topComposers: topComposers,
            dailyDiscoveries: dailies,
            profile: try profile().map {
                PersonalExport.ProfileEntry(
                    recordID: $0.recordID, createdAt: $0.createdAt, givenName: $0.givenName,
                    onboardedAt: $0.onboardedAt)
            }
        )
    }

    private func records(for workID: String) throws -> [WorkRecord] {
        try context.fetch(FetchDescriptor<WorkRecord>(predicate: #Predicate { $0.workID == workID }))
    }

    private func update(workID: String, _ change: (inout WorkRecordValues, Date) -> Void) throws {
        let moment = now()
        let kept = consolidate(try records(for: workID))
        let before = kept?.values
        var values =
            before
            ?? WorkRecordValues(recordID: UUID().uuidString, workID: workID, createdAt: moment, modifiedAt: moment)
        change(&values, moment)
        if values != before {
            values.modifiedAt = moment
        }
        switch (kept, values.isBlank) {
        case (let kept?, true): context.delete(kept)
        case (let kept?, false): kept.apply(values)
        case (nil, false): context.insert(WorkRecord(values: values))
        case (nil, true): break
        }
        if context.hasChanges {
            try context.save()
        }
    }

    @discardableResult
    private func consolidate(_ records: [WorkRecord]) -> WorkRecord? {
        guard let merged = WorkRecordMerge.merge(records.map(\.values)) else { return nil }
        var kept: WorkRecord?
        for record in records {
            if record.recordID == merged.kept.recordID, kept == nil {
                kept = record
            } else {
                context.delete(record)
            }
        }
        if let kept, kept.values != merged.kept {
            kept.apply(merged.kept)
        }
        return kept
    }

    private func updateProfile(_ change: (inout ProfileValues, Date) -> Void) throws {
        let moment = now()
        let kept = try consolidateProfiles()
        let before = kept?.values ?? ProfileValues(recordID: UUID().uuidString, createdAt: moment)
        var values = before
        change(&values, moment)
        if values != before {
            if let kept {
                kept.apply(values)
            } else {
                context.insert(Profile(values: values))
            }
        }
        if context.hasChanges {
            try context.save()
        }
    }

    @discardableResult
    private func consolidateProfiles() throws -> Profile? {
        let profiles = try context.fetch(FetchDescriptor<Profile>())
        guard let merged = ProfileMerge.merge(profiles.map(\.values)),
            let kept = profiles.first(where: { $0.recordID == merged.recordID && $0.createdAt == merged.createdAt })
        else { return nil }
        for profile in profiles where profile !== kept {
            context.delete(profile)
        }
        if kept.values != merged {
            kept.apply(merged)
        }
        return kept
    }

    @discardableResult
    private func keepFirst(_ dailies: [DailyDiscovery]) -> DailyDiscovery? {
        guard let kept = dailies.min(by: Self.isEarlier) else { return nil }
        for daily in dailies where daily !== kept {
            context.delete(daily)
        }
        return kept
    }

    private static func isEarlier(_ left: DailyDiscovery, _ right: DailyDiscovery) -> Bool {
        (left.createdAt, left.recordID) < (right.createdAt, right.recordID)
    }

    private static func slot(_ entry: TopComposerEntry) -> TopComposerSlot {
        TopComposerSlot(composerID: entry.composerID, position: entry.position, modifiedAt: entry.modifiedAt)
    }
}
