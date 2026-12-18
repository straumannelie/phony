import SwiftUI

enum RecordList: String, Hashable, CaseIterable {
    case masterpieces
    case toListen
    case discoveries

    var title: String {
        switch self {
        case .masterpieces: "Masterpieces"
        case .toListen: "To Listen"
        case .discoveries: "All discoveries"
        }
    }

    func includes(_ values: WorkRecordValues) -> Bool {
        switch self {
        case .masterpieces: values.isDiscovered && values.rating == .masterpiece
        case .toListen: values.isToListen
        case .discoveries: values.isDiscovered
        }
    }
}

enum Route: Hashable {
    case composer(String)
    case work(String)
    case records(RecordList)
}

struct RootView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house") { stack { HomeView() } }
            Tab("Composers", systemImage: "person.2") { stack { ComposersView() } }
            Tab("Add", systemImage: "plus.circle") { stack { AddView() } }
            Tab("Explore", systemImage: "magnifyingglass") { stack { ExploreView() } }
            Tab("Library", systemImage: "books.vertical") { stack { LibraryView() } }
        }
        .alert("Something went wrong", isPresented: isShowingFailure) {
            Button("OK") {}
        } message: {
            Text(services.failure ?? "")
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active {
                services.reconcile()
            }
        }
    }

    private var isShowingFailure: Binding<Bool> {
        Binding(get: { services.failure != nil }, set: { if !$0 { services.failure = nil } })
    }

    private func stack(@ViewBuilder content: () -> some View) -> some View {
        NavigationStack {
            content()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .composer(let id): ComposerDetailView(composerID: id)
                    case .work(let id): WorkDetailView(workID: id)
                    case .records(let list): RecordListView(list: list)
                    }
                }
        }
    }
}
