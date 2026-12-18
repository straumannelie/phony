import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.scenePhase) private var scenePhase
    @Query(
        filter: #Predicate<WorkRecord> { $0.isDiscovered && $0.discoveryDay != nil },
        sort: \WorkRecord.discoveryDay, order: .reverse
    ) private var dated: [WorkRecord]
    @State private var daily: WorkSummary?
    @State private var isLoaded = false

    var body: some View {
        List {
            Section("Daily discovery") {
                if let daily {
                    NavigationLink(value: Route.work(daily.id)) {
                        WorkLabel(work: daily)
                    }
                    .accessibilityIdentifier("daily-discovery")
                } else if isLoaded {
                    Text("Nothing left to discover today.")
                }
            }
            Section("Latest discoveries") {
                if dated.isEmpty {
                    Text("No dated discovery yet.").foregroundStyle(.secondary)
                }
                ForEach(dated.prefix(5)) { record in
                    WorkLink(workID: record.workID, detail: record.discoveryDay)
                }
            }
        }
        .navigationTitle("Home")
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            daily = services.dailyDiscovery()
            isLoaded = true
        }
    }
}
