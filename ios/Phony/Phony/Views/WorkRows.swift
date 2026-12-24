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

extension Collection {
    nonisolated var nilIfEmpty: Self? {
        isEmpty ? nil : self
    }
}
