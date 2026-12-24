import SwiftData
import SwiftUI

struct MasterpiecesView: View {
    let services: AppServices
    @Environment(\.pageMargin) private var margin
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(MastheadState.self) private var masthead
    @Query private var records: [WorkRecord]
    @State private var summaries: [String: WorkSummary] = [:]
    @State private var order = ListOrder.dateAdded

    var body: some View {
        let masterpieces = PersonalCollection.masterpieces(records.map(\.values))
        let works = WorkLists.ordered(WorkLists.listed(masterpieces, summaries: summaries), by: order)
        ScrollView {
            VStack(spacing: 0) {
                LibraryPageTitle(title: "Masterpieces", ornament: .oval)
                RuledLine { PersonalCount(count: masterpieces.count) }
                    .padding(.top, Spacing.xxSmall)
                    .padding(.bottom, Spacing.small)
                if masterpieces.isEmpty {
                    EmptyPage(
                        title: "No masterpiece yet", message: "Rate a discovery Masterpiece to find its score here."
                    ) {
                        EmptyView()
                    }
                    .padding(.top, Spacing.xHuge * 2)
                } else {
                    shelves(works)
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .libraryPage("Masterpieces")
        .toolbar {
            if !masterpieces.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { OrderMenu(order: $order) }
                    .sharedBackgroundVisibility(.hidden)
            }
        }
        .task(id: Set(masterpieces.map(\.workID))) {
            let ids = Set(masterpieces.map(\.workID))
            summaries = services.read([:]) { try $0.summaries(ids: ids) }
        }
    }

    private func shelves(_ works: [ListedWork]) -> some View {
        let columns = typeSize.isAccessibilitySize ? 1 : 2
        let available = masthead.width - 2 * margin
        let coverWidth = (available - CGFloat(columns - 1) * Layout.coverGap) / CGFloat(columns)
        return LazyVStack(alignment: .leading, spacing: 17) {
            ForEach(Array(stride(from: 0, to: works.count, by: columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: Layout.coverGap) {
                    ForEach(works[start..<min(start + columns, works.count)]) { work in
                        NavigationLink(value: Route.work(work.id)) {
                            ScoreCover(work: work.summary, width: coverWidth)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("cover-\(work.id)")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ToListenView: View {
    let services: AppServices
    let openCatalogue: () -> Void
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @State private var summaries: [String: WorkSummary] = [:]
    @State private var order = ListOrder.dateAdded

    var body: some View {
        let waiting = PersonalCollection.toListen(records.map(\.values))
        let works = WorkLists.ordered(WorkLists.listed(waiting, summaries: summaries), by: order)
        List {
            VStack(spacing: 0) {
                LibraryPageTitle(title: "To Listen", ornament: .bookmark)
                RuledLine { PersonalCount(count: waiting.count) }.padding(.top, Spacing.medium)
            }
            .listRow(margin: margin)
            .listRowSeparator(.hidden)
            if waiting.isEmpty {
                EmptyPage(
                    title: "Nothing saved yet", message: "Tap the bookmark on a work’s page to save it for later."
                ) {
                    UnderlinedAction(title: "Open the catalogue", action: openCatalogue)
                        .accessibilityIdentifier("to-listen-open-catalogue")
                }
                .padding(.top, Spacing.xHuge * 2)
                .listRow(margin: margin)
                .listRowSeparator(.hidden)
            }
            ForEach(Array(works.enumerated()), id: \.element.id) { index, work in
                NavigationLink(value: Route.work(work.id)) {
                    row(work.summary, numeral: MovementTitle.roman(index + 1) ?? "")
                }
                .navigationLinkIndicatorVisibility(.hidden)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button("Remove") {
                        services.write { try $0.setToListen(false, workID: work.id) }
                    }
                    .tint(Palette.sanguine)
                }
                .listRow(margin: margin)
                .listRowSeparator(index == 0 ? .hidden : .visible, edges: .top)
                .listRowSeparator(index == works.count - 1 ? .hidden : .visible, edges: .bottom)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.paper)
        .animation(.easeInOut(duration: 0.25), value: works.map(\.id))
        .libraryPage("To Listen")
        .toolbar {
            if !waiting.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { OrderMenu(order: $order) }
                    .sharedBackgroundVisibility(.hidden)
            }
        }
        .task(id: Set(waiting.map(\.workID))) {
            let ids = Set(waiting.map(\.workID))
            summaries = services.read([:]) { try $0.summaries(ids: ids) }
        }
    }

    private func row(_ work: WorkSummary, numeral: String) -> some View {
        let title = work.displayTitle
        return HStack(alignment: .center, spacing: 17) {
            ScoreSlip(composerID: work.composerID, numeral: numeral)
            VStack(alignment: .leading, spacing: 2) {
                Text(work.composerFullName).textStyle(.byline).foregroundStyle(Palette.blue)
                Text(title.main).textStyle(.workRow).foregroundStyle(Palette.ink)
                if let detail = title.detail {
                    Text(detail).textStyle(.meta).foregroundStyle(Palette.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(work.spokenLabel)
        .accessibilityValue("Position \(numeral)")
    }
}

struct AllDiscoveriesView: View {
    let services: AppServices
    let adding: AddPresenter
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @State private var summaries: [String: WorkSummary] = [:]
    @State private var order = ListOrder.composer
    @State private var isSearching = false
    @State private var query = ""
    @State private var found: Set<String>?
    @FocusState private var isFocused: Bool

    var body: some View {
        let discoveries = RecentDiscoveries.ordered(records.map(\.values), timeZone: .current)
        let ids = Set(discoveries.map(\.workID))
        let listed = WorkLists.listed(discoveries, summaries: summaries)
        let works = found.map { found in listed.filter { found.contains($0.id) } } ?? listed
        VStack(spacing: 0) {
            if isSearching {
                searchBar
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    LibraryPageTitle(title: "All Discoveries", ornament: .dot, size: isSearching ? 36 : 40)
                    if !isSearching {
                        HStack {
                            PersonalCount(count: discoveries.count)
                            Spacer(minLength: Spacing.small)
                            if !discoveries.isEmpty {
                                OrderMenu(order: $order)
                            }
                        }
                        .padding(.top, Spacing.small)
                    }
                    Rectangle().fill(Palette.blue).frame(height: Layout.rule)
                        .padding(.top, isSearching ? Spacing.small : Spacing.xxSmall)
                        .accessibilityHidden(true)
                    if discoveries.isEmpty {
                        EmptyPage(title: "Nothing discovered yet", message: "Every work you add is listed here.") {
                            UnderlinedAction(title: "Add a discovery") { adding.present(.search) }
                                .accessibilityIdentifier("discoveries-add")
                        }
                        .padding(.top, Spacing.xHuge * 2)
                    } else if works.isEmpty && found != nil {
                        Text("No discovery found for “\(query)”.")
                            .textStyle(.ui)
                            .foregroundStyle(Palette.secondary)
                            .padding(.top, Spacing.large)
                    } else if order == .composer {
                        grouped(WorkLists.grouped(works))
                    } else {
                        flat(WorkLists.ordered(works, by: order))
                    }
                }
                .padding(.horizontal, margin)
                .padding(.bottom, Spacing.xHuge)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Palette.paper)
        .libraryPage("All Discoveries")
        .toolbar(isSearching ? .hidden : .automatic, for: .navigationBar)
        .toolbar {
            if !discoveries.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isSearching = true
                        isFocused = true
                    } label: {
                        Image(systemName: "magnifyingglass").foregroundStyle(Palette.blue)
                    }
                    .accessibilityLabel("Search my discoveries")
                    .accessibilityIdentifier("discoveries-search-open")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .task(id: ids) {
            summaries = services.read([:]) { try $0.summaries(ids: ids) }
        }
        .task(id: SearchKey(query: query, ids: ids)) {
            found =
                query.allSatisfy(\.isWhitespace)
                ? nil : services.read([]) { try $0.workIDs(matching: query, among: ids) }
        }
    }

    private struct SearchKey: Equatable {
        let query: String
        let ids: Set<String>
    }

    private var searchBar: some View {
        HStack(spacing: Spacing.medium) {
            SearchField(
                prompt: "Search works or composers", text: $query, isFocused: $isFocused,
                identifier: "discoveries-search"
            )
            .onAppear { isFocused = query.isEmpty }
            Button("Done") {
                isFocused = false
                query = ""
                isSearching = false
            }
            .textStyle(.ui)
            .foregroundStyle(Palette.blue)
            .frame(minHeight: Layout.minimumHit)
            .accessibilityIdentifier("discoveries-search-done")
        }
        .padding(.horizontal, margin)
        .padding(.vertical, Spacing.medium)
    }

    private func grouped(_ groups: [ListedGroup]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(groups) { group in
                ComposerIndexHeading(name: group.name)
                    .padding(.top, group.id == groups.first?.id ? Spacing.medium : Spacing.xLarge)
                rows(group.works, showsComposer: false)
            }
        }
    }

    private func flat(_ works: [ListedWork]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            rows(works, showsComposer: true)
        }
        .padding(.top, Spacing.small)
    }

    private func rows(_ works: [ListedWork], showsComposer: Bool) -> some View {
        ForEach(Array(works.enumerated()), id: \.element.id) { index, work in
            if index > 0 {
                Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
            }
            NavigationLink(value: Route.work(work.id)) {
                WorkRow(
                    title: work.summary.displayTitle.main,
                    overline: showsComposer ? work.summary.composerFullName : nil,
                    detail: work.summary.displayTitle.detail,
                    trailing: work.values.rating == .masterpiece ? .rating(.masterpiece) : .none
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

struct ComposerIndexHeading: View {
    let name: ComposerName
    var showsRule = true

    var body: some View {
        HStack(spacing: Spacing.small) {
            Text(
                "\(given)\(Text(name.family.uppercased()).font(TextStyle.smallCaps.font).tracking(TextStyle.smallCaps.tracking))"
            )
            .foregroundStyle(Palette.blue)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            if showsRule {
                Rectangle().fill(Palette.blue.opacity(0.35)).frame(height: Layout.rule).frame(minWidth: Spacing.medium)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name.given, name.family].compactMap(\.self).joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
    }

    private var given: Text {
        guard let given = name.given else { return Text(verbatim: "") }
        return Text("\(given)  ").font(TextStyle.byline.font).tracking(TextStyle.byline.tracking)
    }
}

extension View {
    func libraryPage(_ title: String) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) } }
    }

    fileprivate func listRow(margin: CGFloat) -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: margin, bottom: 0, trailing: margin))
            .listRowBackground(Palette.paper)
            .listRowSeparatorTint(Palette.rule)
    }
}
