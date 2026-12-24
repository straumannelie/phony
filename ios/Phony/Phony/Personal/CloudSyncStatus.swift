import CloudKit
import CoreData
import Foundation

nonisolated struct CloudSyncEvent: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case setup
        case receiving
        case sending
    }

    enum Problem: Equatable, Sendable {
        case noAccount
        case failed
    }

    let kind: Kind
    let endedAt: Date
    let problem: Problem?
}

extension CloudSyncEvent {
    nonisolated init?(_ notification: Notification) {
        let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
        guard let event = notification.userInfo?[key] as? NSPersistentCloudKitContainer.Event,
            let endedAt = event.endDate
        else { return nil }
        let kind: Kind? =
            switch event.type {
            case .setup: .setup
            case .import: .receiving
            case .export: .sending
            @unknown default: nil
            }
        guard let kind else { return nil }
        self.init(kind: kind, endedAt: endedAt, problem: event.succeeded ? nil : Self.problem(for: event.error))
    }

    nonisolated static func problem(for error: (any Error)?) -> Problem {
        let missingAccountCode = 134_400
        let accountCodes: [CKError.Code] = [.notAuthenticated, .accountTemporarilyUnavailable]
        guard let error = error as NSError? else { return .failed }
        let isAccountMissing =
            error.domain == NSCocoaErrorDomain && error.code == missingAccountCode
            || error.domain == CKErrorDomain && accountCodes.map(\.rawValue).contains(error.code)
        return isAccountMissing ? .noAccount : .failed
    }
}

nonisolated struct CloudSyncStatus: Equatable, Sendable {
    enum Summary: Equatable, Sendable {
        case waiting
        case sent(Date)
        case failed
        case noAccount
    }

    private(set) var lastSentAt: Date?
    private var problems: [CloudSyncEvent.Kind: CloudSyncEvent.Problem] = [:]

    init(lastSentAt: Date? = nil) {
        self.lastSentAt = lastSentAt
    }

    var summary: Summary {
        if problems.values.contains(.noAccount) {
            .noAccount
        } else if !problems.isEmpty {
            .failed
        } else {
            lastSentAt.map(Summary.sent) ?? .waiting
        }
    }

    mutating func record(_ event: CloudSyncEvent) {
        if let problem = event.problem {
            problems[event.kind] = problem
            return
        }
        problems = problems.filter { $0.key != event.kind && $0.key != .setup && $0.value != .noAccount }
        if event.kind == .sending {
            lastSentAt = event.endedAt
        }
    }
}
