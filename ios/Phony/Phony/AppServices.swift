import Foundation
import Observation

@Observable
final class AppServices {
    let catalogue: Catalogue
    let store: PersonalStore
    var failure: String?

    @ObservationIgnored private let cloudSync = CloudSyncMonitor()

    init(catalogue: Catalogue, store: PersonalStore) {
        self.catalogue = catalogue
        self.store = store
    }

    var today: LocalDay {
        LocalDay(date: .now, timeZone: .current)
    }

    func read<Value>(_ fallback: Value, _ body: (Catalogue) throws -> Value) -> Value {
        attempt(fallback) { try body(catalogue) }
    }

    func write(_ body: (PersonalStore) throws -> Void) {
        attempt(()) { try body(store) }
    }

    func save(_ body: (PersonalStore) throws -> Void) -> String? {
        do {
            try body(store)
            return nil
        } catch {
            store.discardChanges()
            return String(describing: error)
        }
    }

    func recordValues(workID: String) -> WorkRecordValues? {
        attempt(nil) { try store.values(for: workID) }
    }

    func reconcile() {
        attempt(()) { try store.reconcile(redirects: try catalogue.redirects()) }
    }

    func dailyDiscovery() -> WorkSummary? {
        attempt(nil) {
            var generator = SystemRandomNumberGenerator()
            guard let pick = try store.dailyDiscovery(on: today, catalogue: catalogue, using: &generator) else {
                return nil
            }
            return try catalogue.summary(id: pick.workID)
        }
    }

    func exportFile() -> URL? {
        attempt(nil) {
            let url = FileManager.default.temporaryDirectory.appending(path: "phony-export-\(today.iso).json")
            try store.export(catalogue: catalogue).json().write(to: url, options: .atomic)
            return url
        }
    }

    func startCloudSync() {
        cloudSync.start { [weak self] in self?.reconcile() }
    }

    private func attempt<Value>(_ fallback: Value, _ body: () throws -> Value) -> Value {
        do {
            return try body()
        } catch {
            failure = String(describing: error)
            return fallback
        }
    }
}
