#if DEBUG
    import Foundation
    import SwiftData

    enum DebugLaunch {
        static let memoryStore = "-phony-memory-store"
        static let cloudKitSchema = "-phony-initialize-cloudkit-schema"
        static let dailyWork = "-phony-daily-work"
        static let welcome = "-phony-welcome"
        static let syncedProfile = "-phony-welcome-synced-profile"

        static func container(arguments: [String], catalogue: Catalogue) throws -> ModelContainer {
            if arguments.contains(cloudKitSchema) {
                try PersonalStore.initializeCloudKitSchema()
            }
            guard arguments.contains(memoryStore) else { return try PersonalStore.container(.device) }
            let container = try PersonalStore.container(.memory)
            let context = container.mainContext
            if arguments.contains(SampleCollection.argument) {
                try SampleCollection.fill(context, givenName: arguments.contains(welcome) ? nil : "Elie")
            }
            if arguments.contains(SampleCollection.wideArgument) {
                try SampleCollection.fillWidely(context, catalogue: catalogue)
            }
            if let workID = value(of: dailyWork, in: arguments), let work = try catalogue.summary(id: workID) {
                context.insert(
                    DailyDiscovery(
                        recordID: UUID().uuidString, day: LocalDay(date: .now, timeZone: .current), workID: work.id,
                        composerID: work.composerID, createdAt: .now))
                try context.save()
            }
            if !arguments.contains(welcome) {
                try PersonalStore(context: context).markOnboarded()
            }
            if arguments.contains(syncedProfile) {
                Task {
                    try await Task.sleep(for: .seconds(6))
                    context.insert(
                        Profile(
                            values: ProfileValues(
                                recordID: UUID().uuidString, createdAt: .now, givenName: "Elie", onboardedAt: .now,
                                modifiedAt: .now)))
                    try context.save()
                }
            }
            return container
        }

        private static func value(of argument: String, in arguments: [String]) -> String? {
            arguments.firstIndex(of: argument).flatMap { arguments.dropFirst($0 + 1).first }
        }
    }
#endif
