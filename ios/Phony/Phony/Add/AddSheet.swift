import SwiftUI

struct AddSheet: View {
    let entry: AddEntry
    let close: () -> Void
    let saved: () -> Void
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            root
                .navigationDestination(for: String.self) { workID in
                    DiscoveryEditor(workID: workID, close: nil, finish: close, saved: saved)
                }
        }
        .tint(Palette.blue)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
    }

    @ViewBuilder
    private var root: some View {
        switch entry {
        case .search:
            AddSearch(close: close) { path.append($0) }
        case .work(let workID):
            DiscoveryEditor(workID: workID, close: close, finish: close, saved: saved)
        }
    }
}

struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
        }
        .accessibilityLabel("Close")
        .accessibilityIdentifier("close-add")
    }
}
