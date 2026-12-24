import SwiftData
import SwiftUI

@main
struct PhonyApp: App {
    @State private var launch = Launch.start()

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .ready(let services, let container):
                WelcomeGate()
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
    case ready(AppServices, ModelContainer)
    case failed(String)

    static func start(arguments: [String] = ProcessInfo.processInfo.arguments) -> Launch {
        do {
            let catalogue = try Catalogue.bundled()
            #if DEBUG
                let cloudSync = CloudSyncMonitor(
                    file: arguments.contains(DebugLaunch.memoryStore) ? nil : CloudSyncMonitor.deviceFile)
            #else
                let cloudSync = CloudSyncMonitor(file: CloudSyncMonitor.deviceFile)
            #endif
            cloudSync.observe()
            #if DEBUG
                let container = try DebugLaunch.container(arguments: arguments, catalogue: catalogue)
            #else
                let container = try PersonalStore.container(.device)
            #endif
            let services = AppServices(
                catalogue: catalogue, store: PersonalStore(context: container.mainContext), cloudSync: cloudSync)
            services.reconcile()
            services.reconcileAfterImports()
            return .ready(services, container)
        } catch {
            return .failed(String(describing: error))
        }
    }
}
