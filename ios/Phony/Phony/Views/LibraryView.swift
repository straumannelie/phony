import SwiftData
import SwiftUI

struct LibraryView: View {
    static let spineCount = 3

    @Environment(AppServices.self) private var services
    @Environment(AddPresenter.self) private var adding
    @Environment(MastheadState.self) private var masthead
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @Query private var topEntries: [TopComposerEntry]
    @Query private var profiles: [Profile]
    @State private var summaries: [String: WorkSummary] = [:]
    @State private var topComposers: [Composer] = []
    @State private var isEditingTop = false
    @State private var isEditingName = false

    private var givenName: String? {
        ProfileMerge.merge(profiles.map(\.values))?.givenName
    }

    var body: some View {
        let width = masthead.width
        let values = records.map(\.values)
        let discoveries = PersonalCollection.discoveries(values)
        let masterpieces = PersonalCollection.masterpieces(values)
        let topIDs = topEntries.orderedComposerIDs
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LibraryFrame(
                    givenName: givenName,
                    works: discoveries.count,
                    composers: Set(discoveries.compactMap { summaries[$0.workID]?.composerID }).count,
                    editName: { isEditingName = true }
                )
                .padding(.top, Spacing.xLarge)
                FavoriteComposers(composers: topComposers, width: width - 2 * margin) { isEditingTop = true }
                    .padding(.top, Spacing.xLarge)
                if discoveries.isEmpty {
                    empty.padding(.top, Spacing.xLarge)
                } else {
                    LibraryMasterpieces(
                        count: masterpieces.count,
                        latest: masterpieces.prefix(Self.spineCount).compactMap { summaries[$0.workID] },
                        composerWidth: 90 * width / Layout.referenceWidth
                    )
                    .padding(.top, Spacing.xLarge)
                }
                LibraryContents()
                    .padding(.top, Spacing.xLarge)
                DataExport()
                    .padding(.top, Spacing.xLarge)
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .navigationTitle("Library")
        .toolbar(.hidden, for: .navigationBar)
        .task(id: Set(discoveries.map(\.workID))) {
            let ids = Set(discoveries.map(\.workID))
            summaries = services.read([:]) { try $0.summaries(ids: ids) }
        }
        .task(id: topIDs) {
            topComposers = services.read([]) { catalogue in try topIDs.compactMap { try catalogue.composer(id: $0) } }
        }
        .sheet(isPresented: $isEditingTop) {
            FavoriteComposersSheet(composers: topComposers)
        }
        .sheet(isPresented: $isEditingName) {
            GivenNameSheet(givenName: givenName ?? "")
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
            Text("Your discoveries will be kept here.")
                .textStyle(.ui)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            UnderlinedAction(title: "Add your first discovery") { adding.present(.search) }
                .accessibilityIdentifier("library-add")
        }
    }
}

struct LibraryFrame: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let givenName: String?
    let works: Int
    let composers: Int
    let editName: () -> Void

    var body: some View {
        let possessive = GivenName.possessive(givenName)
        Button(action: editName) {
            VStack(spacing: 0) {
                WordFittingText(
                    text: "LIBRARY", fontName: TextStyle.libraryTitle.postScriptName, sizes: [56, 50, 44, 36],
                    tracking: 0.065, relativeTo: .largeTitle, alignment: .center
                )
                .foregroundStyle(Palette.blue)
            }
            .padding(.top, typeSize.isAccessibilitySize ? Spacing.xLarge : Spacing.small)
            .padding(.bottom, typeSize.isAccessibilitySize ? Spacing.huge : Spacing.small)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([possessive, "Library"].compactMap(\.self).joined(separator: " "))
        .accessibilityHint(possessive == nil ? "Adds your first name" : "Changes your first name")
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("library-title")
        .background { Rectangle().strokeBorder(Palette.blue, lineWidth: Layout.rule).accessibilityHidden(true) }
        .overlay(alignment: .top) {
            Button(action: editName) {
                Text(verbatim: (possessive ?? "") + PersonalNumber.overhang)
                    .font(.custom("Caveat-Regular", size: 36, relativeTo: .title))
                    .foregroundStyle(Palette.sanguine)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .rotationEffect(.degrees(-3))
                    .padding(.horizontal, Spacing.xLarge)
                    .background { Palette.paper.frame(height: 4) }
                    .frame(minHeight: Layout.minimumHit)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Spacing.huge)
            .opacity(possessive == nil ? 0 : 1)
            .disabled(possessive == nil)
            .accessibilityHidden(true)
            .alignmentGuide(.top) { $0[VerticalAlignment.center] }
        }
        .overlay(alignment: .bottom) {
            counts
                .padding(.horizontal, Spacing.large)
                .background { Palette.paper.frame(height: 4) }
                .alignmentGuide(.bottom) { $0[VerticalAlignment.center] }
        }
        .padding(.bottom, typeSize.isAccessibilitySize ? Spacing.huge : Spacing.medium)
    }

    private var counts: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                workCount
                composerCount
            }
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) { workCount }
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) { composerCount }
            }
            .background(Palette.paper)
        }
        .textStyle(.ui)
        .foregroundStyle(Palette.blue)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("library-counts")
    }

    @ViewBuilder
    private var workCount: some View {
        PersonalNumber(value: works)
        if works == 0 {
            Text("works")
        } else {
            Text(works == 1 ? "work by" : "works by")
        }
    }

    @ViewBuilder
    private var composerCount: some View {
        if works > 0 {
            PersonalNumber(value: composers)
            Text(composers == 1 ? "composer" : "composers")
        }
    }
}

struct FavoriteComposers: View {
    let composers: [Composer]
    let width: CGFloat
    let edit: () -> Void

    private var portraitWidth: CGFloat { max(72 * width / 394, 40) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(spacing: Spacing.xSmall) {
                Text("Favorite Composers")
                    .textStyle(.heading)
                    .foregroundStyle(Palette.blue)
                    .accessibilityAddTraits(.isHeader)
                FavoriteStar().accessibilityHidden(true)
                Spacer(minLength: Spacing.small)
                Button(action: edit) {
                    Image(systemName: "pencil")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Palette.sanguine)
                        .frame(minWidth: Layout.minimumHit, minHeight: Layout.minimumHit, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit favorite composers")
                .accessibilityIdentifier("edit-favorite-composers")
            }
            if composers.isEmpty {
                Button(action: edit) {
                    Text("Choose up to four composers.")
                        .textStyle(.ui)
                        .foregroundStyle(Palette.secondary)
                        .frame(minHeight: Layout.minimumHit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                block
            }
        }
    }

    private var block: some View {
        HStack(spacing: Spacing.small) {
            names([0, 2], alignment: .trailing)
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    portrait(0)
                    portrait(1)
                }
                HStack(spacing: 4) {
                    portrait(2)
                    portrait(3)
                }
            }
            .background {
                ZStack {
                    Rectangle().frame(width: Layout.rule)
                    Rectangle().frame(height: Layout.rule)
                }
                .foregroundStyle(Palette.blue.opacity(0.6))
                .accessibilityHidden(true)
            }
            .padding(5)
            .overlay { Rectangle().strokeBorder(Palette.blue, lineWidth: Layout.rule) }
            .fixedSize()
            names([1, 3], alignment: .leading)
        }
    }

    @ViewBuilder
    private func portrait(_ position: Int) -> some View {
        let height = portraitWidth * 93 / 72
        if composers.indices.contains(position) {
            NavigationLink(value: Route.composer(composers[position].id)) {
                Portrait(composer: composers[position], showsPlaceholderText: false)
                    .id(composers[position].id)
                    .frame(width: portraitWidth, height: height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(composers[position].completeName)
            .accessibilityIdentifier("favorite-\(position + 1)")
        } else {
            Palette.paper.frame(width: portraitWidth, height: height).accessibilityHidden(true)
        }
    }

    private func names(_ positions: [Int], alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            name(positions[0], alignment: alignment)
            Rectangle().fill(Palette.rule).frame(height: Layout.rule)
            name(positions[1], alignment: alignment)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func name(_ position: Int, alignment: HorizontalAlignment) -> some View {
        let frame = Alignment(horizontal: alignment, vertical: .center)
        Group {
            if composers.indices.contains(position) {
                let name = ComposerName(composers[position])
                NavigationLink(value: Route.composer(composers[position].id)) {
                    VStack(alignment: alignment, spacing: 2) {
                        if let given = name.given {
                            WordFittingText(
                                text: given, fontName: TextStyle.byline.postScriptName, sizes: [17.5, 15.5, 14],
                                tracking: -0.026, alignment: alignment, singleLineSizes: [17.5, 16, 15]
                            )
                        }
                        WordFittingText(
                            text: name.family.uppercased(), fontName: TextStyle.smallCaps.postScriptName,
                            sizes: [19.8, 18.5, 17.25, 16, 15, 14, 13, 12, 11], tracking: 0.017, relativeTo: .headline,
                            alignment: alignment
                        )
                    }
                    .foregroundStyle(Palette.blue)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: frame)
    }
}

struct LibraryMasterpieces: View {
    let count: Int
    let latest: [WorkSummary]
    let composerWidth: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
            NavigationLink(value: Route.masterpieces) {
                HStack(spacing: Spacing.small) {
                    Text("Masterpieces").textStyle(.heading).foregroundStyle(Palette.blue)
                    Spacer(minLength: Spacing.small)
                    PersonalNumber(value: count)
                    Image(systemName: "chevron.right").font(.system(size: 18)).foregroundStyle(Palette.blue)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: Layout.minimumHit)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("library-masterpieces")
            VStack(spacing: 3) {
                ForEach(latest) { work in
                    NavigationLink(value: Route.work(work.id)) {
                        ScoreSpine(work: work, composerWidth: composerWidth)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("spine-\(work.id)")
                }
            }
            if count == 0 {
                Text("The works you rate Masterpiece appear here.")
                    .textStyle(.ui)
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct LibraryContents: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let entries: [(numeral: String, title: String, route: Route, identifier: String)] = [
        ("I", "To Listen", .toListen, "library-to-listen"),
        ("II", "All Discoveries", .allDiscoveries, "library-all-discoveries"),
        ("III", "Journal", .journal, "library-journal"),
        ("IV", "Statistics", .statistics, "library-statistics"),
    ]

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 0) {
                ForEach(0..<4) { index in
                    entry(index)
                    if index < 3 {
                        rule
                    }
                }
            }
        } else {
            HStack(spacing: Spacing.medium) {
                column(0, 2)
                column(1, 3)
            }
        }
    }

    private var rule: some View {
        Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
    }

    private func column(_ first: Int, _ second: Int) -> some View {
        VStack(spacing: 0) {
            entry(first)
            rule
            entry(second)
        }
    }

    private func entry(_ index: Int) -> some View {
        let entry = Self.entries[index]
        return NavigationLink(value: entry.route) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(entry.numeral)
                    .font(.custom("Lora-Regular", size: 14.5, relativeTo: .subheadline))
                    .foregroundStyle(Palette.secondary)
                    .frame(width: 32, alignment: .leading)
                    .accessibilityHidden(true)
                Text(entry.title)
                    .font(.custom("Lora-Regular", size: 19.5, relativeTo: .title3))
                    .tracking(-0.6)
                    .foregroundStyle(Palette.blue)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(entry.identifier)
    }
}

struct DataExport: View {
    @Environment(AppServices.self) private var services
    @State private var file: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
            Group {
                if let file {
                    ShareLink(item: file) { label("Share \(file.lastPathComponent)", symbol: "square.and.arrow.up") }
                } else {
                    Button {
                        file = services.exportFile()
                    } label: {
                        label("Export my data", symbol: "doc.badge.arrow.up")
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("library-export")
        }
        .onDisappear { file = nil }
    }

    private func label(_ title: String, symbol: String) -> some View {
        HStack(spacing: Spacing.xSmall) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(title)
        }
        .textStyle(.meta)
        .foregroundStyle(Palette.secondary)
        .frame(minHeight: Layout.minimumHit)
        .contentShape(Rectangle())
    }
}

struct StatisticsView: View {
    @Environment(\.pageMargin) private var margin

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.xxLarge) {
                LibraryPageTitle(title: "Statistics", ornament: .soundholes)
                Text("The statistics of your collection come with the next version.")
                    .textStyle(.ui)
                    .foregroundStyle(Palette.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, margin)
        }
        .background(Palette.paper)
        .navigationTitle("Statistics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) } }
    }
}
