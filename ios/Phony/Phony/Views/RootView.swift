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

enum AppTab: Hashable {
    case home
    case composers
    case add
    case catalogue
    case library
}

struct RootView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection = AppTab.home
    @State private var isAdding = false

    var body: some View {
        TabView(selection: tabSelection) {
            Tab("Home", image: "TabHome", value: .home) { stack { HomeView() } }
            Tab("Composers", image: "TabComposers", value: .composers) { stack { ComposersView() } }
            Tab(value: .add) {
                Color.clear
            } label: {
                Label("Add", image: "TabAddSanguine")
            }
            Tab("Catalogue", image: "TabCatalogue", value: .catalogue) { stack { CatalogueView() } }
            Tab("Library", image: "TabLibrary", value: .library) { stack { LibraryView() } }
        }
        .sheet(isPresented: $isAdding) {
            NavigationStack {
                AddView()
                    .searchPresentationToolbarBehavior(.avoidHidingContent)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { isAdding = false }
                                .accessibilityIdentifier("close-add")
                        }
                    }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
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

    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { selection },
            set: { tab in
                if tab == .add {
                    isAdding = true
                } else {
                    selection = tab
                }
            }
        )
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
