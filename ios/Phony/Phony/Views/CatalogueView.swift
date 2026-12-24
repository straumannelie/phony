import SwiftData
import SwiftUI

@Observable
final class CatalogueBrowser {
    var filter = CatalogueFilter()
    var status = CatalogueStatus.all
    var order = CatalogueOrder.byComposer
    var path: [Route] = []
    var options: [FilterFamily: [FilterOption]] = [:]
    var composerNames: [String: String] = [:]

    var isInitial: Bool { filter.isEmpty && status == .all && order == .byComposer }

    func reset() {
        filter = CatalogueFilter()
        status = .all
        order = .byComposer
    }

    func load(_ services: AppServices) {
        guard options.isEmpty else { return }
        for family in FilterFamily.allCases {
            options[family] = services.read([]) { try $0.filterOptions(family) }
        }
        composerNames = Dictionary(services.read([]) { try $0.composers() }.map { ($0.id, $0.name) }) { first, _ in
            first
        }
    }

    func labels(of family: FilterFamily) -> String {
        let values = filter.values(of: family)
        let labels =
            family == .composer
            ? values.map { composerNames[$0] ?? $0 }
            : values.map { value in options[family]?.first { $0.value == value }?.label ?? value }
        guard family == .era else {
            return labels.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.joined(separator: ", ")
        }
        let order = (options[.era] ?? []).map(\.label)
        return labels.sorted { (order.firstIndex(of: $0) ?? 0) < (order.firstIndex(of: $1) ?? 0) }
            .joined(separator: ", ")
    }
}

struct CatalogueView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.pageMargin) private var margin
    let browser: CatalogueBrowser
    @FocusState private var isSearching: Bool

    var body: some View {
        @Bindable var browser = browser
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                SearchField(
                    prompt: "Search works or composers", text: $browser.filter.query, isFocused: $isSearching,
                    identifier: "catalogue-search"
                )
                .onSubmit(open)
                .padding(.bottom, Spacing.xLarge)
                families
                StatusPicker(status: $browser.status)
                    .padding(.top, Spacing.xLarge)
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.large)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            OpenCatalogueButton(action: open)
                .padding(.horizontal, margin)
                .padding(.vertical, Spacing.small)
                .background(Palette.paper)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Palette.paper)
        .navigationTitle("Catalogue")
        .toolbar(.hidden, for: .navigationBar)
        .task { browser.load(services) }
    }

    private func open() {
        isSearching = false
        browser.path.append(.catalogueResults)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Catalogue")
                .textStyle(.sectionTitle)
                .foregroundStyle(Palette.blue)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.small)
            if !browser.isInitial {
                Button("Reset") {
                    withAnimation(.easeInOut(duration: 0.2)) { browser.reset() }
                }
                .textStyle(.ui)
                .foregroundStyle(Palette.blue)
                .frame(minHeight: Layout.minimumHit)
                .accessibilityIdentifier("catalogue-reset")
            }
        }
        .frame(minHeight: 60)
        .padding(.top, Spacing.small)
        .padding(.bottom, Spacing.xSmall)
    }

    private var families: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
            ForEach(Array(FilterFamily.allCases.enumerated()), id: \.element) { index, family in
                if index > 0 {
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                }
                FilterFamilyRow(
                    family: family,
                    selection: browser.filter.values(of: family).isEmpty ? nil : browser.labels(of: family),
                    examples: CatalogueTitle.examples(
                        browser.options[family] ?? [], family: family, composerNames: browser.composerNames),
                    open: { browser.path.append(.catalogueOptions(family)) },
                    clear: { withAnimation(.easeInOut(duration: 0.2)) { browser.filter.clear(family) } }
                )
            }
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
        }
    }
}

struct FilterFamilyRow: View {
    let family: FilterFamily
    let selection: String?
    let examples: String
    let open: () -> Void
    let clear: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.small) {
            Button(action: open) {
                Group {
                    if let selection {
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                            name.fixedSize()
                            DottedLeader().frame(minWidth: Spacing.large)
                            Text(selection)
                                .font(.custom("Lora-Italic", size: 25, relativeTo: .title2))
                                .tracking(-0.6)
                                .foregroundStyle(Palette.blue)
                                .multilineTextAlignment(.trailing)
                                .fixedSize(horizontal: false, vertical: true)
                                .layoutPriority(1)
                        }
                    } else {
                        HStack(spacing: Spacing.small) {
                            VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                                name
                                Text(examples).textStyle(.ui).foregroundStyle(Palette.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right").font(.system(size: 18)).foregroundStyle(Palette.blue)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .padding(.vertical, Spacing.xSmall)
                .frame(minHeight: 75)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(family.rawValue)
            .accessibilityValue(selection ?? "Any")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("filter-\(family.id.lowercased())")
            if selection != nil {
                Button(action: clear) {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(Palette.blue)
                        .frame(minWidth: Layout.minimumHit, minHeight: Layout.minimumHit)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear \(family.rawValue)")
                .accessibilityIdentifier("clear-\(family.id.lowercased())")
                .padding(.trailing, -Spacing.small)
            }
        }
    }

    private var name: some View {
        Text(family.rawValue)
            .font(.custom("Lora-Regular", size: 27, relativeTo: .title2))
            .tracking(-0.8)
            .foregroundStyle(Palette.ink)
    }
}

struct StatusPicker: View {
    @Binding var status: CatalogueStatus

    var body: some View {
        Picker("Status", selection: $status) {
            ForEach(CatalogueStatus.allCases, id: \.self) { status in
                Text(status.rawValue).tag(status)
            }
        }
        .pickerStyle(.segmented)
        .controlSize(.large)
        .accessibilityIdentifier("catalogue-status")
    }
}

struct OpenCatalogueButton: View {
    let action: () -> Void

    var body: some View {
        FramedButton(title: "Open the Catalogue", action: action)
            .accessibilityIdentifier("open-catalogue")
    }
}

struct FramedButton: View {
    @Environment(\.isEnabled) private var isEnabled
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title)
                    .font(.custom("Lora-Regular", size: 25, relativeTo: .title2))
                    .tracking(-0.5)
                    .padding(.horizontal, Spacing.xxLarge)
                    .padding(.vertical, Spacing.small)
                HStack {
                    Spacer()
                    Image(systemName: "arrow.right").font(.system(size: 22, weight: .light))
                        .accessibilityHidden(true)
                }
                .padding(.trailing, Spacing.large)
            }
            .foregroundStyle(isEnabled ? Palette.paper : Palette.secondary)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(isEnabled ? Palette.blue : Palette.control)
            .overlay {
                Rectangle().strokeBorder(Palette.paper.opacity(0.7), lineWidth: Layout.rule).padding(5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(FramedButtonStyle())
    }
}

private struct FramedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct FilterOptionsView: View {
    @Environment(\.pageMargin) private var margin
    let browser: CatalogueBrowser
    let family: FilterFamily
    @State private var query = ""
    @FocusState private var isSearching: Bool

    private var options: [FilterOption] {
        let all = browser.options[family] ?? []
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return all }
        return all.filter {
            $0.label.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    var body: some View {
        let selected = browser.filter.values(of: family)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(family.rawValue)
                        .textStyle(.sectionTitle)
                        .foregroundStyle(Palette.blue)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Spacing.small)
                    if !selected.isEmpty {
                        Button("Clear") { browser.filter.clear(family) }
                            .textStyle(.ui)
                            .foregroundStyle(Palette.blue)
                            .frame(minHeight: Layout.minimumHit)
                            .accessibilityIdentifier("options-clear")
                    }
                }
                .padding(.top, Spacing.small)
                .padding(.bottom, Spacing.medium)
                if (browser.options[family]?.count ?? 0) > 20 {
                    SearchField(
                        prompt: "Search \(family.rawValue.lowercased())s", text: $query, isFocused: $isSearching,
                        identifier: "options-search"
                    )
                    .padding(.bottom, Spacing.medium)
                }
                Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                        if index > 0 {
                            Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                        }
                        row(option, isSelected: selected.contains(option.value))
                    }
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Palette.paper)
        .navigationTitle(family.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) }
        }
    }

    private func row(_ option: FilterOption, isSelected: Bool) -> some View {
        Button {
            browser.filter.toggle(option.value, in: family)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                Text(option.label)
                    .textStyle(.workRow)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(option.count)").textStyle(.meta).foregroundStyle(Palette.secondary)
                Image(systemName: "checkmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.blue)
                    .opacity(isSelected ? 1 : 0)
                    .frame(width: 22)
            }
            .padding(.vertical, Spacing.small)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(option.label)
        .accessibilityValue(isSelected ? "Selected, \(option.count) works" : "\(option.count) works")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("option-\(option.label)")
    }
}

struct CatalogueResultsView: View {
    let services: AppServices
    @Bindable var browser: CatalogueBrowser
    @Environment(\.pageMargin) private var margin
    @Environment(\.dismiss) private var dismiss
    @Query private var records: [WorkRecord]
    @State private var works: [WorkSummary] = []
    @State private var loadedFilter: CatalogueFilter?
    @State private var layout = ResultsLayout()

    private var discovered: [String: WorkRecordValues] {
        let values = records.map(\.values)
        return Dictionary(
            ComposerWorks.discovered(values, among: Set(values.map(\.workID))).map { ($0.workID, $0) }
        ) { first, _ in first }
    }

    var body: some View {
        let discovered = discovered
        let natural = CatalogueTitle.natural(browser.filter)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: Spacing.xSmall) {
                    FittingTitle(text: natural ?? CatalogueTitle.fallback, sizes: [50, 44, 38, 32])
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("results-title")
                    summary(natural: natural)
                }
                .padding(.bottom, Spacing.medium)
                Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
                controls
                StatusPicker(status: $browser.status)
                    .padding(.bottom, Spacing.small)
                if layout.count == 0 && layout.isLoaded {
                    empty
                } else {
                    switch browser.order {
                    case .byComposer: grouped(discovered)
                    case .byTitle: titled(discovered)
                    }
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .navigationTitle(natural ?? CatalogueTitle.fallback)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) }
        }
        .task(
            id: LayoutKey(
                filter: browser.filter, status: browser.status, order: browser.order,
                discovered: Set(discovered.keys))
        ) {
            if loadedFilter != browser.filter {
                works = services.read([]) { try $0.catalogueWorks(browser.filter) }
                loadedFilter = browser.filter
            }
            layout = ResultsLayout(
                works: CatalogueResults.filter(works, status: browser.status, discovered: Set(discovered.keys)),
                order: browser.order, isRanked: browser.filter.trimmedQuery != nil
            )
        }
    }

    private func summary(natural: String?) -> some View {
        let criteria =
            natural == nil ? CatalogueTitle.criteria(browser.filter, composerNames: browser.composerNames) : []
        let count = layout.count == 1 ? "1 work" : "\(layout.count) works"
        return Text((criteria + [count]).joined(separator: " · "))
            .textStyle(.meta)
            .foregroundStyle(Palette.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .opacity(layout.isLoaded ? 1 : 0)
            .accessibilityIdentifier("results-summary")
    }

    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center) {
                orderMenu.fixedSize()
                Spacer(minLength: Spacing.small)
                filtersButton.fixedSize()
            }
            VStack(alignment: .leading, spacing: 0) {
                orderMenu
                filtersButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Spacing.small)
    }

    private var orderMenu: some View {
        Menu {
            Picker("Order", selection: $browser.order) {
                ForEach(CatalogueOrder.allCases, id: \.self) { order in
                    Text(order.rawValue).tag(order)
                }
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                Text(browser.order.rawValue)
                    .font(.custom("Lora-Italic", size: 23.5, relativeTo: .title3))
                    .tracking(-0.5)
                Image(systemName: "chevron.down").font(.system(size: 15, weight: .medium))
            }
            .foregroundStyle(Palette.blue)
            .frame(minHeight: Layout.minimumHit)
        }
        .accessibilityLabel("Order, \(browser.order.rawValue)")
        .accessibilityIdentifier("results-order")
    }

    private var filtersButton: some View {
        Button {
            dismiss()
        } label: {
            HStack(spacing: Spacing.xSmall) {
                Image(systemName: "slider.horizontal.3").font(.system(size: 18))
                Text(filtersLabel)
            }
            .textStyle(.ui)
            .foregroundStyle(Palette.blue)
            .frame(minHeight: Layout.minimumHit)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("results-filters")
    }

    private var filtersLabel: String {
        let count = browser.filter.activeFamilies.count
        return count == 0 ? "Filters" : "Filters (\(count))"
    }

    private var empty: some View {
        VStack(spacing: Spacing.medium) {
            Text("No work matches these criteria.")
                .font(.custom("Lora-Italic", size: 21, relativeTo: .body))
                .foregroundStyle(Palette.blue)
                .multilineTextAlignment(.center)
            UnderlinedAction(title: "Review the filters") { dismiss() }
                .accessibilityIdentifier("results-review")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.huge)
    }

    private func grouped(_ discovered: [String: WorkRecordValues]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(layout.groups, id: \.composerID) { group in
                HStack(spacing: Spacing.medium) {
                    Text(group.composerName)
                        .font(.custom("Lora-Italic", size: 23.5, relativeTo: .title3))
                        .tracking(-0.5)
                        .foregroundStyle(Palette.blue)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).frame(minWidth: Spacing.large)
                        .accessibilityHidden(true)
                }
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.xLarge)
                .padding(.bottom, Spacing.xxSmall)
                ForEach(Array(group.works.enumerated()), id: \.element.id) { index, work in
                    if index > 0 {
                        Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                    }
                    row(work, discovered: discovered, showsComposer: false)
                }
            }
        }
    }

    private func titled(_ discovered: [String: WorkRecordValues]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(layout.titled.enumerated()), id: \.element.id) { index, work in
                if index > 0 {
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                }
                row(work, discovered: discovered, showsComposer: true)
            }
        }
        .padding(.top, Spacing.small)
    }

    private func row(_ work: WorkSummary, discovered: [String: WorkRecordValues], showsComposer: Bool) -> some View {
        NavigationLink(value: Route.work(work.id)) {
            WorkRow(
                title: work.displayTitle.main,
                overline: showsComposer ? work.composerFullName : nil,
                detail: work.displayTitle.detail,
                trailing: trailing(discovered[work.id])
            )
            .padding(.vertical, Spacing.xxSmall)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func trailing(_ values: WorkRecordValues?) -> WorkRow.Trailing {
        guard let values else { return .none }
        return values.rating == .masterpiece ? .rating(.masterpiece) : .discovered
    }
}

private struct LayoutKey: Equatable {
    let filter: CatalogueFilter
    let status: CatalogueStatus
    let order: CatalogueOrder
    let discovered: Set<String>
}

private struct ResultsLayout {
    var groups: [WorkGroup] = []
    var titled: [WorkSummary] = []
    var count = 0
    var isLoaded = false

    init() {}

    init(works: [WorkSummary], order: CatalogueOrder, isRanked: Bool) {
        switch order {
        case .byComposer: groups = CatalogueResults.byComposer(works, isRanked: isRanked)
        case .byTitle: titled = CatalogueResults.byTitle(works)
        }
        count = works.count
        isLoaded = true
    }
}
