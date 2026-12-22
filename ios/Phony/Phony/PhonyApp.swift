import SwiftData
import SwiftUI

@main
struct PhonyApp: App {
    @State private var launch = Launch.start()

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .ready(let services, let container):
                RootView()
                    .environment(services)
                    .modelContainer(container)
            case .failed(let message):
                ContentUnavailableView(
                    "Phony cannot start", systemImage: "exclamationmark.triangle", description: Text(message)
                )
            }
        }
    }
}

enum Launch {
    static let memoryStoreArgument = "-phony-memory-store"
    static let cloudKitSchemaArgument = "-phony-initialize-cloudkit-schema"

    case ready(AppServices, ModelContainer)
    case failed(String)

    static func start(arguments: [String] = ProcessInfo.processInfo.arguments) -> Launch {
        do {
            #if DEBUG
                if arguments.contains(cloudKitSchemaArgument) {
                    try PersonalStore.initializeCloudKitSchema()
                }
            #endif
            let catalogue = try Catalogue.bundled()
            let container = try PersonalStore.container(arguments.contains(memoryStoreArgument) ? .memory : .device)
            let services = AppServices(catalogue: catalogue, store: PersonalStore(context: container.mainContext))
            services.reconcile()
            services.startCloudSync()
            return .ready(services, container)
        } catch {
            return .failed(String(describing: error))
        }
    }
}
