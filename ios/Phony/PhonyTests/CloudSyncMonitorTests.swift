import CoreData
import Foundation
import Testing

@testable import Phony

struct CloudSyncMonitorTests {
    nonisolated private static let count = 200
    nonisolated private static let sentDates = (0..<count).map {
        Date(timeIntervalSince1970: 1_797_939_000 + Double($0))
    }

    private func postFromTheBackgroundWhileTheMainThreadWaits(to center: NotificationCenter) -> DispatchTimeoutResult {
        let posted = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            for sentAt in Self.sentDates {
                for kind in [CloudSyncEvent.Kind.sending, .receiving] {
                    let event = CloudSyncEvent(kind: kind, endedAt: sentAt, problem: nil)
                    center.post(name: NSPersistentCloudKitContainer.eventChangedNotification, object: event)
                }
            }
            posted.signal()
        }
        return posted.wait(timeout: .now() + 5)
    }

    @Test(.timeLimit(.minutes(1)))
    func iCloudNeverWaitsForTheMainThreadAndEveryEventArrivesInOrder() async throws {
        let center = NotificationCenter()
        let monitor = CloudSyncMonitor()
        monitor.observe(center) { $0.object as? CloudSyncEvent }
        #expect(postFromTheBackgroundWhileTheMainThreadWaits(to: center) == .success)
        #expect(monitor.status.summary == .waiting)

        var sentBeforeEachImport: [Date?] = []
        monitor.onImport = { sentBeforeEachImport.append(monitor.status.lastSentAt) }
        while sentBeforeEachImport.count < Self.count {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(sentBeforeEachImport == Self.sentDates)
    }
}
