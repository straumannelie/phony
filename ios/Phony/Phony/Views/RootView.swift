import SwiftUI

enum Route: Hashable {
    case composer(String)
    case allWorks(String)
    case genre(String, String)
    case myDiscoveries(String)
    case work(String)
    case masterpieces
    case toListen
    case allDiscoveries
    case journal
    case journalDay(LocalDay)
    case statistics
    case about
    case credits
    case license(String)
    case catalogueResults
    case catalogueOptions(FilterFamily)
}

enum AppTab: String, Hashable {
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
    @State private var adding = AddPresenter()
    @State private var catalogue = CatalogueBrowser()

    var body: some View {
        TabView(selection: tabSelection) {
            Tab("Home", image: "TabHome", value: .home) { stack { HomeView() } }
            Tab("Composers", image: "TabComposers", value: .composers) { stack { ComposersView() } }
            Tab(value: .add) {
                VStack(spacing: 0) {
                    Masthead(compaction: 0)
                    Palette.paper
                }
            } label: {
                Label("Add", image: "TabAddSanguine")
            }
            Tab("Catalogue", image: "TabCatalogue", value: .catalogue) {
                stack(path: $catalogue.path) { CatalogueView(browser: catalogue) }
            }
            Tab("Library", image: "TabLibrary", value: .library) { stack { LibraryView() } }
        }
        .sheet(item: $adding.entry) { entry in
            AddSheet(entry: entry, close: adding.close, saved: adding.closeAfterSaving)
        }
        .overlay(alignment: .bottom) { SavedConfirmation(adding: adding) }
        .sensoryFeedback(.success, trigger: adding.savedCount)
        .environment(adding)
        #if DEBUG
            .onAppear {
                if let tab = UserDefaults.standard.string(forKey: "phony-tab").flatMap(AppTab.init(rawValue:)) {
                    selection = tab
                }
            }
        #endif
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
                    let previous = selection
                    selection = .add
                    adding.present(.search)
                    Task { selection = previous }
                } else {
                    selection = tab
                }
            }
        )
    }

    private var isShowingFailure: Binding<Bool> {
        Binding(get: { services.failure != nil }, set: { if !$0 { services.failure = nil } })
    }

    private func stack(path: Binding<[Route]>? = nil, @ViewBuilder content: @escaping () -> some View) -> some View {
        MastheadStack(path: path) {
            content()
                .compactsMasthead()
                .navigationDestination(for: Route.self) { route in
                    Group {
                        switch route {
                        case .composer(let id): ComposerDetailView(services: services, composerID: id)
                        case .allWorks(let id): AllWorksView(services: services, composerID: id)
                        case .genre(let id, let genre): GenreWorksView(services: services, composerID: id, genre: genre)
                        case .myDiscoveries(let id): MyDiscoveriesView(services: services, composerID: id)
                        case .work(let id): WorkDetailView(workID: id, services: services, adding: adding)
                        case .masterpieces: MasterpiecesView(services: services)
                        case .toListen: ToListenView(services: services) { selection = .catalogue }
                        case .allDiscoveries: AllDiscoveriesView(services: services, adding: adding)
                        case .journal: JournalView(services: services, adding: adding)
                        case .journalDay(let day): JournalDayView(services: services, day: day)
                        case .statistics: StatisticsView(services: services, adding: adding)
                        case .about: AboutView(services: services)
                        case .credits: CreditsView()
                        case .license(let name): LicenseView(name: name)
                        case .catalogueResults: CatalogueResultsView(services: services, browser: catalogue)
                        case .catalogueOptions(let family): FilterOptionsView(browser: catalogue, family: family)
                        }
                    }
                    .compactsMasthead()
                    .opaqueNavigationBar()
                }
        }
    }
}
