import SwiftData
import SwiftUI

struct ComposerDetailView: View {
    let services: AppServices
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @Query private var topEntries: [TopComposerEntry]
    let composerID: String
    @State private var composer: Composer?
    @State private var works: [WorkSummary] = []

    var body: some View {
        ScrollView {
            if let composer {
                let discovered = ComposerWorks.discovered(records.map(\.values), among: Set(works.map(\.id)))
                let isFavourite = topEntries.composerIDs.contains(composer.id)
                VStack(alignment: .leading, spacing: 0) {
                    ComposerNameBlock(composer: composer, isFavourite: isFavourite)
                        .padding(.top, Spacing.small)
                    Rectangle().fill(Palette.blue).frame(height: Layout.rule)
                        .padding(.top, Spacing.large)
                        .accessibilityHidden(true)
                    ComposerAbout(composer: composer)
                        .padding(.vertical, Spacing.large)
                    DiscoveredCounter(count: discovered.count, composerID: composer.id)
                    EssentialWorks(
                        composerID: composer.id,
                        works: ComposerWorks.essential(works),
                        discovered: Dictionary(discovered.map { ($0.workID, $0) }) { first, _ in first }
                    )
                    .padding(.top, Spacing.xLarge)
                }
                .padding(.horizontal, margin)
                .padding(.bottom, Spacing.xHuge)
            }
        }
        .background(Palette.paper)
        .navigationTitle(composer?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) }
        }
        .task(id: composerID) {
            composer = services.read(nil) { try $0.composer(id: composerID) }
            works = services.read([]) { try $0.works(composerID: composerID) }
        }
    }
}

struct ComposerNameBlock: View {
    let composer: Composer
    let isFavourite: Bool

    var body: some View {
        let name = ComposerName(composer)
        VStack(spacing: Spacing.xSmall) {
            HStack(spacing: Spacing.medium) {
                rule
                if let given = name.given {
                    Text(given)
                        .font(.custom("Lora-Italic", size: 30, relativeTo: .title))
                        .tracking(-0.8)
                        .foregroundStyle(Palette.blue)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                    rule
                }
            }
            FittingTitle(
                text: name.family, sizes: [64, 54, 44, 36], tracking: -0.035, starSize: isFavourite ? 26 : nil
            )
            .accessibilityAddTraits(.isHeader)
            SeparatedLine(
                items: [
                    composer.years.map { SeparatedLine.Item(text: $0, isItalic: false) },
                    composer.nationality.map { SeparatedLine.Item(text: $0, isItalic: false) },
                    composer.epoch.map { SeparatedLine.Item(text: $0, isItalic: true) },
                ]
                .compactMap(\.self)
            )
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            [
                composer.completeName, isFavourite ? "Favourite composer" : nil, composer.years, composer.nationality,
                composer.epoch,
            ]
            .compactMap(\.self).joined(separator: ", ")
        )
    }

    private var rule: some View {
        Rectangle().fill(Palette.blue).frame(height: Layout.rule).frame(minWidth: Spacing.large)
    }
}

struct FittingTitle: View {
    let text: String
    let sizes: [CGFloat]
    var tracking: CGFloat = -0.03
    var starSize: CGFloat?
    var dotted = false
    var alignment = HorizontalAlignment.center

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(sizes, id: \.self) { size in
                label(size).fixedSize()
            }
            label(sizes.last ?? 36).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }

    private func label(_ size: CGFloat) -> some View {
        HStack(alignment: .top, spacing: Spacing.xxSmall) {
            Group {
                if dotted {
                    Text("\(Text(text))\(Text(".").foregroundStyle(Palette.sanguine))")
                } else {
                    Text(text)
                }
            }
            .font(.custom("Lora-Regular", size: size, relativeTo: .largeTitle))
            .tracking(size * tracking)
            .foregroundStyle(Palette.blue)
            .multilineTextAlignment(alignment == .leading ? .leading : .center)
            if let starSize {
                FavoriteStar(size: starSize).padding(.top, size * 0.1)
            }
        }
    }
}

struct SeparatedLine: View {
    struct Item: Hashable {
        let text: String
        let isItalic: Bool
    }

    let items: [Item]
    var alignment = HorizontalAlignment.center

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.small) {
                ForEach(Array(items.enumerated()), id: \.element) { index, item in
                    if index > 0 {
                        Rectangle().fill(Palette.rule).frame(width: Layout.rule, height: 26)
                    }
                    text(item).fixedSize()
                }
            }
            VStack(alignment: alignment, spacing: Spacing.xxSmall) {
                ForEach(items, id: \.self) { text($0).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    @ViewBuilder
    private func text(_ item: Item) -> some View {
        if item.isItalic {
            Text(item.text).font(.custom("Lora-Italic", size: 19, relativeTo: .body)).foregroundStyle(Palette.blue)
        } else {
            Text(item.text).textStyle(.ui).foregroundStyle(Palette.secondary)
        }
    }
}

struct ComposerAbout: View {
    let composer: Composer
    @State private var isExpanded = false
    @State private var fullHeight: CGFloat = 0
    @State private var shownHeight: CGFloat = 0

    static let collapsedLines = 9

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.large) {
            Portrait(composer: composer)
                .frame(width: 136, height: 172)
            VStack(alignment: .leading, spacing: Spacing.medium) {
                if let biography = composer.biography {
                    Text(biography.text)
                        .textStyle(.prose)
                        .foregroundStyle(Palette.ink)
                        .lineSpacing(3)
                        .lineLimit(isExpanded ? nil : Self.collapsedLines)
                        .background {
                            Text(biography.text)
                                .textStyle(.prose)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                                .hidden()
                                .onGeometryChange(for: CGFloat.self) {
                                    $0.size.height
                                } action: {
                                    fullHeight = $0
                                }
                        }
                        .onGeometryChange(for: CGFloat.self) {
                            $0.size.height
                        } action: {
                            shownHeight = $0
                        }
                    if isExpanded || fullHeight > shownHeight + 1 {
                        Button(isExpanded ? "Less" : "More") {
                            withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
                        }
                        .textStyle(.ui)
                        .foregroundStyle(Palette.blue)
                        .accessibilityIdentifier("biography-more")
                    }
                    if let source = biography.revisionURL ?? biography.sourceURL, let url = URL(string: source) {
                        Link(destination: url) {
                            HStack(alignment: .firstTextBaseline, spacing: Spacing.xxSmall) {
                                Text(
                                    [biography.attribution ?? "Wikipedia", biography.license]
                                        .compactMap(\.self).joined(separator: ", ")
                                )
                                Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .medium))
                                    .accessibilityHidden(true)
                            }
                            .textStyle(.meta)
                            .foregroundStyle(Palette.blue)
                            .multilineTextAlignment(.leading)
                        }
                        .accessibilityIdentifier("biography-source")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct DiscoveredCounter: View {
    let count: Int
    let composerID: String

    var body: some View {
        VStack(spacing: 0) {
            rule
            if count > 0 {
                NavigationLink(value: Route.myDiscoveries(composerID)) {
                    label(showsChevron: true)
                }
                .buttonStyle(.plain)
            } else {
                label(showsChevron: false)
            }
            rule
        }
    }

    private var rule: some View {
        Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
    }

    private func label(showsChevron: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Text("\(count)").textStyle(.personalNumber).foregroundStyle(Palette.sanguine)
            Text(count == 1 ? "work discovered" : "works discovered").textStyle(.ui).foregroundStyle(Palette.blue)
            DiscoveredDot()
                .alignmentGuide(.firstTextBaseline) { $0.height + 2 }
                .accessibilityHidden(true)
            Spacer(minLength: Spacing.small)
            if showsChevron {
                Image(systemName: "chevron.right").font(.system(size: 18)).foregroundStyle(Palette.blue)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Spacing.small)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("composer-progress")
    }
}

struct EssentialWorks: View {
    let composerID: String
    let works: [WorkSummary]
    let discovered: [String: WorkRecordValues]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: works.isEmpty ? "Works" : "Essential Works", rule: .below) {
                NavigationLink(value: Route.allWorks(composerID)) {
                    HStack(spacing: Spacing.xxSmall) {
                        Text("All Works")
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: Layout.minimumHit)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("all-works")
            }
            ComposerWorkRows(works: works, discovered: discovered, marksMasterpieces: true)
        }
    }
}

struct ComposerWorkRows: View {
    let works: [WorkSummary]
    let discovered: [String: WorkRecordValues]
    var marksMasterpieces = false

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(works.enumerated()), id: \.element.id) { index, work in
                if index > 0 {
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                }
                NavigationLink(value: Route.work(work.id)) {
                    WorkRow(
                        title: work.displayTitle.main,
                        detail: work.displayTitle.detail,
                        trailing: trailing(for: work)
                    )
                    .padding(.vertical, Spacing.xxSmall)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func trailing(for work: WorkSummary) -> WorkRow.Trailing {
        guard let values = discovered[work.id] else { return .none }
        return marksMasterpieces && values.rating == .masterpiece ? .rating(.masterpiece) : .discovered
    }
}

struct ComposerByline: View {
    let composer: Composer?
    let isFavourite: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.small) {
                rule
                name(size: 21).fixedSize()
                rule
            }
            name(size: 21).fixedSize()
            name(size: 17).fixedSize()
            name(size: 14).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func name(size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xxSmall) {
            Text(composer?.completeName ?? "")
                .font(.custom("Lora-Italic", size: size, relativeTo: .headline))
                .tracking(-size * 0.025)
                .foregroundStyle(Palette.blue)
                .multilineTextAlignment(.center)
            if isFavourite {
                FavoriteStar(size: size * 0.8)
            }
        }
    }

    private var rule: some View {
        Rectangle().fill(Palette.blue).frame(width: 40, height: Layout.rule)
    }
}

struct ComposerPageHeader<Accessory: View>: View {
    let title: String
    var dotted = false
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        VStack(spacing: 0) {
            FittingTitle(text: title, sizes: [50, 44, 38, 32], dotted: dotted)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Spacing.large)
            accessory()
        }
    }
}

struct WorkCountLine<Control: View>: View {
    let count: Int
    var isPersonal = false
    @ViewBuilder let control: () -> Control

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: Spacing.small) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                    if isPersonal {
                        Text("\(count)").textStyle(.personalNumber).foregroundStyle(Palette.sanguine)
                        Text(count == 1 ? "work" : "works")
                    } else {
                        Text(count == 1 ? "1 work" : "\(count) works")
                    }
                }
                .font(.custom("Lora-Italic", size: 21, relativeTo: .body))
                .foregroundStyle(Palette.blue)
                .fixedSize()
                Spacer(minLength: Spacing.small)
                control()
            }
            .padding(.vertical, Spacing.medium)
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
        }
    }
}

struct DottedLeader: View {
    var body: some View {
        Canvas { context, size in
            var x: CGFloat = 1
            while x < size.width {
                context.fill(
                    Path(ellipseIn: CGRect(x: x - 0.75, y: 0, width: 1.5, height: 1.5)), with: .color(Palette.secondary)
                )
                x += 5
            }
        }
        .frame(height: 1.5)
        .accessibilityHidden(true)
    }
}

enum WorkOrder: Hashable {
    case byGenre
    case byDate
    case alphabetical
}

struct AllWorksView: View {
    let services: AppServices
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @Query private var topEntries: [TopComposerEntry]
    let composerID: String
    @State private var composer: Composer?
    @State private var works: [WorkSummary] = []
    @State private var order = WorkOrder.byGenre

    var body: some View {
        let discovered = ComposerWorks.discovered(records.map(\.values), among: Set(works.map(\.id)))
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ComposerPageHeader(title: "All Works") {
                    DiscoveredCounter(count: discovered.count, composerID: composerID)
                }
                WorkCountLine(count: works.count) {
                    Picker("Order", selection: $order) {
                        Text("By Genre").tag(WorkOrder.byGenre)
                        Text("A–Z").tag(WorkOrder.alphabetical)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .accessibilityIdentifier("all-works-order")
                }
                switch order {
                case .alphabetical:
                    ComposerWorkRows(
                        works: ComposerWorks.alphabetical(works),
                        discovered: Dictionary(discovered.map { ($0.workID, $0) }) { first, _ in first }
                    )
                default:
                    genres
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .navigationTitle("All Works")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ComposerByline(composer: composer, isFavourite: topEntries.composerIDs.contains(composerID))
            }
        }
        .task(id: composerID) {
            composer = services.read(nil) { try $0.composer(id: composerID) }
            works = services.read([]) { try $0.works(composerID: composerID) }
        }
    }

    private var genres: some View {
        VStack(spacing: 0) {
            ForEach(ComposerWorks.genres(works), id: \.genre) { genre in
                NavigationLink(value: Route.genre(composerID, genre.genre)) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
                        Text(genre.genre)
                            .font(.custom("Lora-Regular", size: 27, relativeTo: .title2))
                            .tracking(-0.8)
                            .foregroundStyle(Palette.ink)
                            .fixedSize()
                        DottedLeader()
                        Text("\(genre.count)")
                            .font(.custom("Inter-Regular", size: 19, relativeTo: .body))
                            .foregroundStyle(Palette.blue)
                            .fixedSize()
                        Image(systemName: "chevron.right").font(.system(size: 17)).foregroundStyle(Palette.blue)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, Spacing.large)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(.plain)
            }
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
        }
    }
}

struct GenreWorksView: View {
    let services: AppServices
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @Query private var topEntries: [TopComposerEntry]
    let composerID: String
    let genre: String
    @State private var composer: Composer?
    @State private var works: [WorkSummary] = []

    var body: some View {
        let discovered = ComposerWorks.discovered(records.map(\.values), among: Set(works.map(\.id)))
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ComposerPageHeader(title: genre) { EmptyView() }
                WorkCountLine(count: works.count) { EmptyView() }
                ComposerWorkRows(
                    works: works,
                    discovered: Dictionary(discovered.map { ($0.workID, $0) }) { first, _ in first }
                )
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .navigationTitle(genre)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ComposerByline(composer: composer, isFavourite: topEntries.composerIDs.contains(composerID))
            }
        }
        .task(id: composerID + genre) {
            composer = services.read(nil) { try $0.composer(id: composerID) }
            let all = services.read([]) { try $0.works(composerID: composerID) }
            works = ComposerWorks.alphabetical(all.filter { $0.genre == genre })
        }
    }
}

struct MyDiscoveriesView: View {
    let services: AppServices
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @Query private var topEntries: [TopComposerEntry]
    let composerID: String
    @State private var composer: Composer?
    @State private var works: [String: WorkSummary] = [:]
    @State private var order = WorkOrder.byDate

    var body: some View {
        let discovered = ComposerWorks.discovered(records.map(\.values), among: Set(works.keys))
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ComposerPageHeader(title: "My Discoveries", dotted: true) {
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                }
                WorkCountLine(count: discovered.count, isPersonal: true) {
                    Picker("Order", selection: $order) {
                        Text("By Date").tag(WorkOrder.byDate)
                        Text("A–Z").tag(WorkOrder.alphabetical)
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                    .accessibilityIdentifier("my-discoveries-order")
                }
                switch order {
                case .alphabetical:
                    alphabetical(discovered)
                default:
                    byDate(discovered)
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .navigationTitle("My Discoveries")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ComposerByline(composer: composer, isFavourite: topEntries.composerIDs.contains(composerID))
            }
        }
        .task(id: composerID) {
            composer = services.read(nil) { try $0.composer(id: composerID) }
            let all = services.read([]) { try $0.works(composerID: composerID) }
            works = Dictionary(all.map { ($0.id, $0) }) { first, _ in first }
        }
    }

    private func byDate(_ discovered: [WorkRecordValues]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(DiscoveriesByDate.sections(discovered, timeZone: .current), id: \.year) { section in
                HStack(spacing: Spacing.medium) {
                    if let year = section.year {
                        Text(String(year)).textStyle(.heading)
                    } else {
                        Text("Undated").font(.custom("Lora-Italic", size: 23.5, relativeTo: .title2))
                    }
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                }
                .foregroundStyle(Palette.blue)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.xLarge)
                .padding(.bottom, Spacing.small)
                ForEach(Array(section.discoveries.enumerated()), id: \.element.workID) { index, values in
                    if index > 0 {
                        Rectangle().fill(Palette.rule).frame(height: Layout.rule)
                            .padding(.leading, Layout.dateMarginWidth + Spacing.medium)
                            .accessibilityHidden(true)
                    }
                    row(values, margin: .some(values.discoveryDay))
                }
            }
        }
    }

    private func alphabetical(_ discovered: [WorkRecordValues]) -> some View {
        let byID = Dictionary(discovered.map { ($0.workID, $0) }) { first, _ in first }
        let ordered = ComposerWorks.alphabetical(discovered.compactMap { works[$0.workID] })
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(ordered.enumerated()), id: \.element.id) { index, work in
                if index > 0 {
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                }
                if let values = byID[work.id] {
                    row(values, margin: nil)
                }
            }
        }
        .padding(.top, Spacing.small)
    }

    private func row(_ values: WorkRecordValues, margin: LocalDay??) -> some View {
        let work = works[values.workID]
        return NavigationLink(value: Route.work(values.workID)) {
            WorkRow(
                title: work?.displayTitle.main ?? "",
                detail: work?.displayTitle.detail,
                margin: margin,
                trailing: values.rating == .masterpiece ? .rating(.masterpiece) : .none
            )
            .padding(.vertical, Spacing.xxSmall)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension Array where Element == TopComposerEntry {
    var composerIDs: Set<String> {
        Set(
            TopComposers.resolve(
                map { TopComposerSlot(composerID: $0.composerID, position: $0.position, modifiedAt: $0.modifiedAt) }
            )
        )
    }
}
