import CoreData
import Foundation

final class CloudSyncMonitor {
    private var observation: Task<Void, Never>?

    func start(onImport: @escaping @MainActor () -> Void) {
        observation?.cancel()
        observation = Task {
            let imports = NotificationCenter.default
                .notifications(named: NSPersistentCloudKitContainer.eventChangedNotification)
                .filter { Self.isFinishedImport($0) }
                .map { _ in () }
            for await _ in imports {
                onImport()
            }
        }
    }

    nonisolated static func isFinishedImport(_ notification: Notification) -> Bool {
        let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
        guard let event = notification.userInfo?[key] as? NSPersistentCloudKitContainer.Event else { return false }
        return event.type == .import && event.endDate != nil && event.succeeded
    }
}
