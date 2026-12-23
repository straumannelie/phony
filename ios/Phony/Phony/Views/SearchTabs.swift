import SwiftData
import SwiftUI

struct AddView: View {
    @Environment(AppServices.self) private var services
    @Query(filter: #Predicate<WorkRecord> { $0.isDiscovered }) private var discovered: [WorkRecord]
    @State private var selected: WorkSummary?

    var body: some View {
        WorkSearch(prompt: "Work to log") { work in
            Button {
                selected = work
            } label: {
                WorkLabel(work: work, isDiscovered: discovered.contains { $0.workID == work.id })
            }
            .tint(.primary)
        }
        .navigationTitle("Add")
        .sheet(item: $selected) { work in
            DiscoveryForm(work: work, values: services.recordValues(workID: work.id))
        }
    }
}

struct CatalogueView: View {
    @Query(filter: #Predicate<WorkRecord> { $0.isDiscovered }) private var discovered: [WorkRecord]

    var body: some View {
        WorkSearch(prompt: "Work, composer or catalogue number") { work in
            NavigationLink(value: Route.work(work.id)) {
                WorkLabel(work: work, isDiscovered: discovered.contains { $0.workID == work.id })
            }
        }
        .navigationTitle("Catalogue")
    }
}
