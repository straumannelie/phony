import CloudKit
import Foundation
import Testing

@testable import Phony

struct CloudSyncStatusTests {
    nonisolated static let sentAt = Date(timeIntervalSince1970: 1_797_939_000)

    private func event(_ kind: CloudSyncEvent.Kind, _ problem: CloudSyncEvent.Problem? = nil) -> CloudSyncEvent {
        CloudSyncEvent(kind: kind, endedAt: Self.sentAt, problem: problem)
    }

    private func summary(_ events: CloudSyncEvent...) -> CloudSyncStatus.Summary {
        var status = CloudSyncStatus()
        for event in events {
            status.record(event)
        }
        return status.summary
    }

    @Test func onlyASuccessfulSendGivesADate() {
        #expect(summary() == .waiting)
        #expect(summary(event(.setup), event(.receiving)) == .waiting)
        #expect(summary(event(.setup), event(.sending)) == .sent(Self.sentAt))
        #expect(summary(event(.sending, .failed)) == .failed)
    }

    @Test func aProblemStaysUntilTheSameExchangeSucceeds() {
        #expect(summary(event(.sending, .failed), event(.receiving)) == .failed)
        #expect(summary(event(.sending), event(.receiving, .failed)) == .failed)
        #expect(summary(event(.sending, .failed), event(.receiving), event(.sending)) == .sent(Self.sentAt))
    }

    @Test func aMissingAccountIsShownFirstAndClearedByAnySuccess() {
        #expect(summary(event(.setup, .noAccount), event(.receiving, .failed)) == .noAccount)
        #expect(summary(event(.setup, .noAccount), event(.sending, .noAccount), event(.setup)) == .waiting)
        #expect(summary(event(.setup, .failed), event(.sending)) == .sent(Self.sentAt))
    }

    @Test func theErrorsOfAMissingAccountAreRecognised() {
        let problem = CloudSyncEvent.problem(for:)
        #expect(problem(NSError(domain: NSCocoaErrorDomain, code: 134_400)) == .noAccount)
        #expect(problem(CKError(.notAuthenticated)) == .noAccount)
        #expect(problem(CKError(.accountTemporarilyUnavailable)) == .noAccount)
        #expect(problem(CKError(.networkUnavailable)) == .failed)
        #expect(problem(CKError(.quotaExceeded)) == .failed)
        #expect(problem(NSError(domain: NSCocoaErrorDomain, code: 134_060)) == .failed)
        #expect(problem(nil) == .failed)
    }

    @Test func theDateOfTheLastSendSurvivesARestart() throws {
        let folder = URL.temporaryDirectory.appending(path: "phony-sync-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "last-sent.json")
        let monitor = CloudSyncMonitor(file: file)
        var imports = 0
        monitor.onImport = { imports += 1 }
        monitor.receive(event(.receiving, .failed))
        #expect(imports == 0)
        monitor.receive(event(.receiving))
        #expect(imports == 1)
        #expect(CloudSyncMonitor(file: file).status.summary == .waiting)
        monitor.receive(event(.sending))
        #expect(CloudSyncMonitor(file: file).status.summary == .sent(Self.sentAt))
        #expect(CloudSyncMonitor().status.summary == .waiting)
    }

    @Test func theDateIsWrittenInFull() throws {
        let zurich = try #require(TimeZone(identifier: "Europe/Zurich"))
        let text = CloudSyncStatus.Summary.sent(Self.sentAt).text(locale: Locale(identifier: "en_GB"), timeZone: zurich)
        #expect(text == "Last sent to your iCloud: 22 December 2026 at 12:30.")
    }
}
