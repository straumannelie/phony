import SwiftData
import SwiftUI
import UIKit

struct HomeView: View {
    static let recentCount = 10

    @Environment(AppServices.self) private var services
    @Environment(AddPresenter.self) private var adding
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pageMargin) private var margin
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var records: [WorkRecord]
    @State private var daily: WorkSummary?
    @State private var isLoaded = false
    @State private var artwork: Artwork?
    @State private var painting: UIImage?
    @State private var summaries: [String: WorkSummary] = [:]
    @State private var isShowingArtwork = false
    @State private var viewport = CGSize.zero
    @State private var heights = DailyCard.Heights()
    @State private var recentHeight: CGFloat = 0

    private var recent: [WorkRecordValues] {
        RecentDiscoveries.ordered(records.map(\.values), timeZone: .current)
    }

    private func fit(isEmpty: Bool) -> DailyCardFit {
        let natural = max(viewport.width - 2 * Layout.homeFrame, 0) * 249 / 410
        guard isEmpty, !typeSize.isAccessibilitySize, viewport.height > 0, heights.header > 0, recentHeight > 0 else {
            return DailyCardFit(naturalPainting: natural)
        }
        return DailyCardFit(
            naturalPainting: natural,
            available: viewport.height - 2 * Layout.homeFrame - Spacing.large - recentHeight - Spacing.small
                - (heights.header - heights.title) - heights.caption,
            title: heights.title
        )
    }

    var body: some View {
        let recent = recent
        let fit = fit(isEmpty: recent.isEmpty)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DailyCard(
                    day: services.today,
                    work: daily,
                    isLoaded: isLoaded,
                    state: daily.flatMap { state(of: $0.id) },
                    toggleToListen: toggleToListen,
                    artwork: artwork,
                    painting: painting,
                    fit: fit,
                    heights: $heights,
                    showArtwork: { isShowingArtwork = true }
                )
                .padding(Layout.homeFrame)
                RecentList(recent: Array(recent.prefix(Self.recentCount)), summaries: summaries) {
                    adding.present(.search)
                }
                .padding(.horizontal, margin)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    recentHeight = $0
                }
                .padding(.top, Spacing.large)
                .padding(.bottom, Spacing.xHuge)
            }
        }
        .onGeometryChange(for: CGSize.self) { proxy in
            CGSize(
                width: proxy.size.width,
                height: proxy.size.height - proxy.safeAreaInsets.top
            )
        } action: { size in
            viewport = size
        }
        .background(Palette.paper)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $isShowingArtwork) {
            if let artwork {
                ArtworkSheet(artwork: artwork, painting: painting)
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            daily = services.dailyDiscovery()
            isLoaded = true
            loadArtwork()
        }
        .task(id: recent.prefix(Self.recentCount).map(\.workID)) {
            for values in recent.prefix(Self.recentCount) where summaries[values.workID] == nil {
                summaries[values.workID] = services.read(nil) { try $0.summary(id: values.workID) }
            }
        }
    }

    private func state(of workID: String) -> DailyCard.State {
        let values = WorkRecordMerge.merge(records.filter { $0.workID == workID }.map(\.values))?.kept
        if values?.isDiscovered == true {
            return .discovered
        }
        return values?.isToListen == true ? .toListen : .open
    }

    private func toggleToListen() {
        guard let daily else { return }
        let isToListen = state(of: daily.id) == .toListen
        services.write { try $0.setToListen(!isToListen, workID: daily.id) }
    }

    private func loadArtwork() {
        let collection = (try? Artworks.bundled()) ?? []
        var chosen = Artworks.artwork(on: services.today, in: collection)
        #if DEBUG
            if let id = UserDefaults.standard.string(forKey: "phony-artwork") {
                chosen = collection.first { $0.id == id } ?? chosen
            }
        #endif
        guard chosen != artwork else { return }
        artwork = chosen
        painting = chosen.flatMap { Artworks.imageURL(of: $0) }.flatMap { UIImage(contentsOfFile: $0.path) }
    }
}

struct DailyCard: View {
    static let titleSizes: [CGFloat] = [TextStyle.workTitle.size, 34, 30, 26, 23, 20]

    @Environment(\.dynamicTypeSize) private var typeSize

    enum State {
        case open
        case toListen
        case discovered
    }

    struct Heights: Equatable {
        var header: CGFloat = 0
        var title: CGFloat = 0
        var caption: CGFloat = 0
    }

    let day: LocalDay
    let work: WorkSummary?
    let isLoaded: Bool
    let state: State?
    let toggleToListen: () -> Void
    let artwork: Artwork?
    let painting: UIImage?
    let fit: DailyCardFit
    @Binding var heights: Heights
    let showArtwork: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        heading
                        Spacer(minLength: Spacing.small)
                        dateLabel
                    }
                    VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                        heading
                        dateLabel
                    }
                }
                Rectangle().fill(Palette.paper.opacity(0.35)).frame(height: Layout.rule)
                    .accessibilityHidden(true)
                if let work {
                    details(work)
                } else if isLoaded {
                    Text("Nothing left to discover today.").textStyle(.ui)
                }
            }
            .foregroundStyle(Palette.paper)
            .padding(.horizontal, Spacing.large)
            .padding(.top, Spacing.large)
            .padding(.bottom, Spacing.xLarge)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                heights.header = $0
            }
            if let artwork {
                paintingView(artwork)
            }
        }
        .background(Palette.blue)
    }

    private var heading: some View {
        Text("Today’s Discovery")
            .font(.custom("Lora-Italic", size: 22, relativeTo: .title3))
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
    }

    private var dateLabel: some View {
        Text(day.date(in: .current) ?? .now, format: .dateTime.weekday(.wide).day().month(.wide))
            .textStyle(.meta)
            .fixedSize()
    }

    private func details(_ work: WorkSummary) -> some View {
        let title = work.displayTitle
        let fields = [title.key.map { "in \($0)" }, title.reference].compactMap(\.self).joined(separator: ", ")
        let subtitle = [fields.nilIfEmpty, title.quotedNickname].compactMap(\.self).joined(separator: " · ")
        return VStack(alignment: .leading, spacing: Spacing.xSmall) {
            HStack(alignment: .top) {
                Text(work.composerFullName).textStyle(.ui)
                Spacer(minLength: Spacing.small)
                marker
            }
            NavigationLink(value: Route.work(work.id)) {
                VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                    mainTitle(title.main)
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.custom("Lora-Italic", size: 22, relativeTo: .title3))
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("daily-discovery")
        }
    }

    private func mainTitle(_ text: String) -> some View {
        HeightLimit(height: fit.maximumTitle) {
            ViewThatFits(in: .vertical) {
                ForEach(typeSize.isAccessibilitySize ? [28] : Self.titleSizes, id: \.self) { size in
                    Text(text)
                        .font(.custom(TextStyle.workTitle.postScriptName, size: size, relativeTo: .largeTitle))
                        .tracking(TextStyle.workTitle.tracking * size / TextStyle.workTitle.size)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            heights.title = $0
        }
    }

    @ViewBuilder
    private var marker: some View {
        switch state {
        case .discovered:
            Image(.markDiscovered)
                .renderingMode(.template)
                .resizable()
                .frame(width: Layout.markDot, height: Layout.markDot)
                .foregroundStyle(Palette.paper)
                .padding(.top, Spacing.xSmall)
                .accessibilityLabel("Discovered")
        case .open, .toListen, nil:
            Button(action: toggleToListen) {
                Image(systemName: state == .toListen ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 22, weight: .light))
                    .frame(minWidth: Layout.minimumHit, minHeight: Layout.minimumHit, alignment: .topTrailing)
            }
            .buttonStyle(.plain)
            .padding(.top, -Spacing.small)
            .accessibilityLabel("To Listen")
            .accessibilityValue(state == .toListen ? "Added" : "Not added")
            .accessibilityIdentifier("daily-to-listen")
        }
    }

    private func paintingView(_ artwork: Artwork) -> some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: fit.painting)
                .overlay {
                    if let painting {
                        Image(uiImage: painting).resizable().scaledToFill()
                    }
                }
                .clipped()
                .accessibilityElement()
                .accessibilityLabel(artwork.altText)
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("daily-painting")
            Button(action: showArtwork) {
                HStack(spacing: Spacing.small) {
                    Text(
                        "\(artwork.artist) · \(Text(artwork.shortTitle).font(.custom("Lora-Italic", size: 15, relativeTo: .subheadline)))"
                    )
                    .textStyle(.meta)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "info.circle").font(.system(size: 18, weight: .light))
                }
                .foregroundStyle(Palette.paper)
                .padding(.horizontal, Spacing.large)
                .padding(.vertical, Spacing.small)
                .frame(minHeight: Layout.minimumHit)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows the painting, its details and credits")
            .accessibilityIdentifier("artwork-caption")
            .onGeometryChange(for: CGFloat.self) {
                $0.size.height
            } action: {
                heights.caption = $0
            }
        }
    }
}

struct HeightLimit: SwiftUI.Layout {
    let height: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: height)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: height))
    }
}

struct RecentList: View {
    let recent: [WorkRecordValues]
    let summaries: [String: WorkSummary]
    let addFirst: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if recent.isEmpty {
                Text("Recent Discoveries")
                    .textStyle(.heading)
                    .foregroundStyle(Palette.blue)
                    .accessibilityAddTraits(.isHeader)
                Button(action: addFirst) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
                        Text("Add your first discovery")
                            .font(.custom("Lora-Italic", size: 25, relativeTo: .title2))
                            .overlay(alignment: .bottom) {
                                Image(.markUnderline)
                                    .renderingMode(.template)
                                    .resizable()
                                    .frame(height: 5)
                                    .foregroundStyle(Palette.sanguine)
                                    .offset(y: 6)
                                    .accessibilityHidden(true)
                            }
                        Image(systemName: "arrow.right").font(.system(size: 20, weight: .light))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(Palette.blue)
                    .frame(minHeight: Layout.minimumHit)
                }
                .buttonStyle(.plain)
                .padding(.top, Spacing.xLarge)
            } else {
                NavigationLink(value: Route.allDiscoveries) {
                    HStack(spacing: Spacing.small) {
                        Text("Recent Discoveries").textStyle(.heading)
                        Image(systemName: "chevron.right").font(.system(size: 18, weight: .regular))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(Palette.blue)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Spacing.small)
                ForEach(Array(recent.enumerated()), id: \.element.workID) { index, values in
                    if index > 0 {
                        Rectangle().fill(Palette.rule).frame(height: Layout.rule)
                            .padding(.leading, Layout.dateMarginWidth + Spacing.medium)
                            .accessibilityHidden(true)
                    }
                    row(values)
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ values: WorkRecordValues) -> some View {
        let summary = summaries[values.workID]
        NavigationLink(value: Route.work(values.workID)) {
            WorkRow(
                title: summary?.displayTitle.main ?? "",
                detail: summary?.composerFullName,
                detailStyle: .ui,
                margin: .some(values.discoveryDay),
                trailing: values.rating == .masterpiece ? .rating(.masterpiece) : .none
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
