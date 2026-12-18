import SwiftData
import SwiftUI

struct ComposersView: View {
    @Environment(AppServices.self) private var services
    @State private var query = ""
    @State private var composers: [Composer] = []

    var body: some View {
        List(composers) { composer in
            NavigationLink(value: Route.composer(composer.id)) {
                ComposerLabel(composer: composer)
            }
        }
        .overlay {
            if composers.isEmpty, !query.allSatisfy(\.isWhitespace) {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationTitle("Composers")
        .searchable(text: $query, prompt: "Composer")
        .autocorrectionDisabled()
        .task(id: query) {
            composers = services.read([]) {
                query.allSatisfy(\.isWhitespace) ? try $0.composers() : try $0.searchComposers(query, limit: 50)
            }
        }
    }
}

struct ComposerLabel: View {
    let composer: Composer

    var body: some View {
        VStack(alignment: .leading) {
            Text(composer.completeName)
            if let details = [composer.years, composer.epoch].compactMap(\.self).nilIfEmpty?.joined(separator: " · ") {
                Text(details).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct ComposerDetailView: View {
    @Environment(AppServices.self) private var services
    @Query(filter: #Predicate<WorkRecord> { $0.isDiscovered }) private var discovered: [WorkRecord]
    let composerID: String
    @State private var composer: Composer?
    @State private var works: [WorkSummary] = []
    @State private var filter = ""

    private var discoveredIDs: Set<String> {
        Set(discovered.map(\.workID))
    }

    private var shownWorks: [WorkSummary] {
        filter.allSatisfy(\.isWhitespace) ? works : works.filter { $0.title.localizedStandardContains(filter) }
    }

    var body: some View {
        List {
            if let composer {
                Section {
                    HStack(alignment: .top) {
                        portrait(composer)
                        VStack(alignment: .leading) {
                            Text(composer.completeName).font(.headline)
                            ForEach(
                                [composer.years, composer.epoch, composer.nationality].compactMap(\.self), id: \.self
                            ) {
                                Text($0).font(.subheadline)
                            }
                        }
                    }
                    Text(
                        "\(works.count(where: { discoveredIDs.contains($0.id) })) discovered of \(works.count) catalogue entries"
                    )
                    .accessibilityIdentifier("composer-progress")
                }
                if let biography = composer.biography {
                    Section("Biography") {
                        Text(biography.text).lineLimit(6)
                        if let source = biography.revisionURL ?? biography.sourceURL, let url = URL(string: source) {
                            Link(
                                [biography.attribution, biography.license].compactMap(\.self).joined(separator: ", "),
                                destination: url
                            )
                            .font(.footnote)
                        }
                    }
                }
            }
            Section("Works") {
                ForEach(shownWorks) { work in
                    NavigationLink(value: Route.work(work.id)) {
                        WorkLabel(work: work, showsComposer: false, isDiscovered: discoveredIDs.contains(work.id))
                    }
                }
            }
        }
        .navigationTitle(composer?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $filter, prompt: "Filter works")
        .task(id: composerID) {
            composer = services.read(nil) { try $0.composer(id: composerID) }
            works = services.read([]) { try $0.works(composerID: composerID) }
        }
    }

    private func portrait(_ composer: Composer) -> some View {
        AsyncImage(url: composer.portraitURL.flatMap(URL.init(string:))) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Image(systemName: "person.crop.square").resizable().scaledToFit().foregroundStyle(.secondary)
        }
        .frame(width: 72, height: 72)
        .clipped()
        .accessibilityHidden(true)
    }
}

extension Collection {
    var nilIfEmpty: Self? {
        isEmpty ? nil : self
    }
}
