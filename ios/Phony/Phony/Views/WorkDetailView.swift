import SwiftData
import SwiftUI

struct WorkDetailView: View {
    @Environment(AppServices.self) private var services
    @Query private var records: [WorkRecord]
    private let workID: String
    @State private var work: Work?
    @State private var isEditing = false
    @State private var isConfirmingRemoval = false

    init(workID: String) {
        self.workID = workID
        _records = Query(filter: #Predicate<WorkRecord> { $0.workID == workID })
    }

    private var values: WorkRecordValues? {
        WorkRecordMerge.merge(records.map(\.values))?.kept
    }

    var body: some View {
        List {
            if let work {
                header(work)
                about(work)
                record(work)
                movements(work)
            }
        }
        .navigationTitle(work?.summary.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: workID) {
            work = services.read(nil) { try $0.work(id: workID) }
        }
        .sheet(isPresented: $isEditing) {
            if let work {
                DiscoveryForm(work: work.summary, values: values)
            }
        }
    }

    private func header(_ work: Work) -> some View {
        Section {
            Text(work.summary.title).font(.headline)
            if let subtitle = work.summary.subtitle {
                Text(subtitle)
            }
            NavigationLink(work.summary.composerName, value: Route.composer(work.summary.composerID))
            if let target = work.redirectTo {
                NavigationLink("Merged into another catalogue entry", value: Route.work(target))
            }
        }
    }

    private func about(_ work: Work) -> some View {
        Section("About") {
            LabeledContent("Genre", value: work.summary.genre)
            optionalRow("Form", work.form)
            optionalRow("Key", work.key)
            optionalRow("Composed", work.composition)
            optionalRow("Catalogue", work.catalogueReferences.nilIfEmpty?.joined(separator: ", "))
            optionalRow("Instruments", work.instruments.nilIfEmpty?.joined(separator: ", "))
            optionalRow("Solo", work.soloInstruments.nilIfEmpty?.joined(separator: ", "))
        }
    }

    private func record(_ work: Work) -> some View {
        Section("My record") {
            if let values, values.isDiscovered {
                Label("Discovered", systemImage: "checkmark.circle.fill")
                optionalRow("Date", values.discoveryDay?.iso)
                optionalRow("Rating", values.rating?.label)
                if values.heardLive {
                    Text("Heard live")
                }
                if let note = values.note {
                    Text(note)
                }
                Button("Edit discovery") { isEditing = true }
                Button("Remove discovery", role: .destructive) { isConfirmingRemoval = true }
                    .confirmationDialog(
                        "Remove this discovery?", isPresented: $isConfirmingRemoval, titleVisibility: .visible
                    ) {
                        Button("Remove discovery", role: .destructive) {
                            services.write { try $0.removeDiscovery(workID: workID) }
                        }
                    } message: {
                        Text("Its date, rating, note and “Heard live” will be erased.")
                    }
            } else {
                Button("Mark as discovered") { isEditing = true }
            }
            Toggle("To Listen", isOn: toListen)
        }
    }

    @ViewBuilder
    private func movements(_ work: Work) -> some View {
        let favourites = values?.favouriteMovements ?? []
        let listed = work.movements.map { FavouriteMovement(musicbrainzID: $0.musicbrainzID, title: $0.title) }
        let all = WorkRecordMerge.union(listed, favourites)
        if !all.isEmpty {
            Section("Movements") {
                ForEach(all, id: \.identity) { movement in
                    let isFavourite = favourites.contains { $0.identity == movement.identity }
                    Button {
                        services.write { try $0.setFavourite(!isFavourite, movement: movement, workID: workID) }
                    } label: {
                        HStack {
                            Text(movement.title)
                            Spacer()
                            Image(systemName: isFavourite ? "star.fill" : "star")
                                .accessibilityLabel(isFavourite ? "Favourite" : "Not favourite")
                        }
                    }
                    .tint(.primary)
                }
            }
        }
    }

    private var toListen: Binding<Bool> {
        Binding(
            get: { values?.isToListen ?? false },
            set: { isOn in services.write { try $0.setToListen(isOn, workID: workID) } }
        )
    }

    @ViewBuilder
    private func optionalRow(_ label: String, _ value: String?) -> some View {
        if let value {
            LabeledContent(label, value: value)
        }
    }
}
