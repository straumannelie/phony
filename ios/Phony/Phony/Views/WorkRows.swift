import SwiftUI

struct WorkLabel: View {
    let work: WorkSummary
    var showsComposer = true
    var isDiscovered = false

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(work.title)
                if let subtitle = work.subtitle {
                    Text(subtitle).font(.subheadline)
                }
                if showsComposer {
                    Text(work.composerName).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if isDiscovered {
                Spacer()
                Image(systemName: "checkmark.circle.fill").accessibilityLabel("Discovered")
            }
        }
    }
}

struct WorkLink: View {
    @Environment(AppServices.self) private var services
    let workID: String
    var detail: String?
    @State private var summary: WorkSummary?

    var body: some View {
        NavigationLink(value: Route.work(workID)) {
            HStack {
                if let summary {
                    WorkLabel(work: summary)
                } else {
                    Text("Work \(workID)")
                }
                if let detail {
                    Spacer()
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .task(id: workID) {
            summary = services.read(nil) { try $0.summary(id: workID) }
        }
    }
}

struct WorkSearch<Row: View>: View {
    @Environment(AppServices.self) private var services
    let prompt: String
    @ViewBuilder let row: (WorkSummary) -> Row
    @State private var query = ""
    @State private var results: [WorkSummary] = []

    var body: some View {
        List(results) { work in
            row(work)
        }
        .overlay {
            if results.isEmpty {
                if query.allSatisfy(\.isWhitespace) {
                    ContentUnavailableView(
                        "Search the catalogue", systemImage: "magnifyingglass",
                        description: Text("Title, composer or catalogue number, such as “mozart k466”.")
                    )
                } else {
                    ContentUnavailableView.search(text: query)
                }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .task(id: query) {
            results = services.read([]) { try $0.searchWorks(query, limit: 50) }
        }
    }
}

extension Collection {
    nonisolated var nilIfEmpty: Self? {
        isEmpty ? nil : self
    }
}
