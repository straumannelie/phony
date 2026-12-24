import CoreData
import Foundation
import Observation

@Observable
final class CloudSyncMonitor {
    private(set) var status: CloudSyncStatus
    @ObservationIgnored var onImport: () -> Void = {}
    @ObservationIgnored private let file: URL?

    init(file: URL? = nil) {
        self.file = file
        status = CloudSyncStatus(lastSentAt: file.flatMap(Self.lastSent))
    }

    static let deviceFile = URL.applicationSupportDirectory.appending(path: "last-sent-to-icloud.json")

    func observe() {
        NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: .main
        ) { [weak self] notification in
            guard let event = CloudSyncEvent(notification) else { return }
            MainActor.assumeIsolated { self?.receive(event) }
        }
    }

    func receive(_ event: CloudSyncEvent) {
        status.record(event)
        guard event.problem == nil else { return }
        switch event.kind {
        case .setup: break
        case .receiving: onImport()
        case .sending: keep(event.endedAt)
        }
    }

    private func keep(_ date: Date) {
        guard let file else { return }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(date).write(to: file, options: .atomic)
    }

    private static func lastSent(in file: URL) -> Date? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Date.self, from: $0) }
    }
}
