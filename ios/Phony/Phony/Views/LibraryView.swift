import SwiftData
import SwiftUI

struct LibraryView: View {
    @Environment(AppServices.self) private var services
    @Query private var records: [WorkRecord]
    @Query(sort: \TopComposerEntry.position) private var topEntries: [TopComposerEntry]
    @State private var topComposers: [Composer] = []
    @State private var isEditingTop = false
    @State private var exportURL: URL?

    private var topIDs: [String] {
        TopComposers.resolve(
            topEntries.map {
                TopComposerSlot(composerID: $0.composerID, position: $0.position, modifiedAt: $0.modifiedAt)
            }
        )
    }

    var body: some View {
        List {
            Section("Top 4 composers") {
                if topComposers.isEmpty {
                    Text("No composer selected yet.").foregroundStyle(.secondary)
                }
                ForEach(topComposers) { composer in
                    NavigationLink(composer.completeName, value: Route.composer(composer.id))
                }
                Button("Edit Top 4") { isEditingTop = true }
            }
            Section("Works") {
                ForEach(RecordList.allCases, id: \.self) { list in
                    NavigationLink(value: Route.records(list)) {
                        LabeledContent(list.title, value: "\(RecordList.works(in: records, list: list).count)")
                    }
                }
            }
            Section("My data") {
                Button("Prepare JSON export") { exportURL = services.exportFile() }
                if let exportURL {
                    ShareLink(item: exportURL) {
                        Label("Share \(exportURL.lastPathComponent)", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .navigationTitle("Library")
        .task(id: topIDs) {
            let ids = topIDs
            topComposers = services.read([]) { catalogue in try ids.compactMap { try catalogue.composer(id: $0) } }
        }
        .sheet(isPresented: $isEditingTop) {
            TopComposersEditor(selected: topComposers)
        }
    }
}

extension RecordList {
    static func works(in records: [WorkRecord], list: RecordList) -> [WorkRecordValues] {
        Dictionary(grouping: records.map(\.values), by: \.workID).values
            .compactMap { WorkRecordMerge.merge($0)?.kept }
            .filter(list.includes)
            .sorted { ($0.modifiedAt, $0.recordID) > ($1.modifiedAt, $1.recordID) }
    }
}

struct RecordListView: View {
    @Query private var records: [WorkRecord]
    let list: RecordList

    var body: some View {
        let works = RecordList.works(in: records, list: list)
        List(works, id: \.recordID) { values in
            WorkLink(workID: values.workID, detail: values.rating.map { String($0.label.prefix(1)) })
        }
        .overlay {
            if works.isEmpty {
                ContentUnavailableView("Nothing here yet", systemImage: "music.note.list")
            }
        }
        .navigationTitle(list.title)
    }
}

struct TopComposersEditor: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State var selected: [Composer]
    @State private var composers: [Composer] = []
    @State private var query = ""

    private var shown: [Composer] {
        query.allSatisfy(\.isWhitespace)
            ? composers : composers.filter { $0.completeName.localizedStandardContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Selected, in order") {
                    ForEach(selected) { composer in
                        Text(composer.completeName)
                    }
                    .onMove { selected.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { selected.remove(atOffsets: $0) }
                }
                Section("All composers") {
                    ForEach(shown) { composer in
                        let isSelected = selected.contains(composer)
                        Button {
                            if isSelected {
                                selected.removeAll { $0 == composer }
                            } else {
                                selected.append(composer)
                            }
                        } label: {
                            HStack {
                                Text(composer.completeName)
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark").accessibilityLabel("Selected")
                                }
                            }
                        }
                        .tint(.primary)
                        .disabled(!isSelected && selected.count >= TopComposers.limit)
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .searchable(text: $query, prompt: "Composer")
            .searchPresentationToolbarBehavior(.avoidHidingContent)
            .navigationTitle("Top 4 composers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        services.write { try $0.setTopComposers(selected.map(\.id)) }
                        dismiss()
                    }
                }
            }
            .task {
                composers = services.read([]) { try $0.composers() }
            }
        }
    }
}
