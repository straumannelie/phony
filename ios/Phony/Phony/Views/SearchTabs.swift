import SwiftData
import SwiftUI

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
