import SwiftData
import SwiftUI
import UIKit

struct HomeView: View {
    static let recentCount = 10
    static let minimumPainting: CGFloat = 56
    static let captionHeight: CGFloat = 46
    static let shortScreen: CGFloat = 560

    @Environment(AppServices.self) private var services
    @Environment(AddPresenter.self) private var adding
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @State private var daily: WorkSummary?
    @State private var isLoaded = false
    @State private var artwork: Artwork?
    @State private var painting: UIImage?
    @State private var summaries: [String: WorkSummary] = [:]
    @State private var isShowingArtwork = false
    @State private var viewport = CGSize.zero
    @State private var headerHeight: CGFloat = 0
    @State private var recentHeight: CGFloat = 0

    private var recent: [WorkRecordValues] {
        RecentDiscoveries.ordered(records.map(\.values), timeZone: .current)
    }

    private func paintingHeight(isEmpty: Bool) -> CGFloat {
        let natural = max(viewport.width - 2 * Layout.homeFrame, 0) * 249 / 410
        guard isEmpty, viewport.height > 0, headerHeight > 0, recentHeight > 0 else { return natural }
        let others = 2 * Layout.homeFrame + headerHeight + Self.captionHeight + Spacing.large + recentHeight
        let available = viewport.height - others - Spacing.small
        return available < Self.minimumPainting ? 0 : min(natural, available)
    }

    var body: some View {
        let recent = recent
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
                    paintingHeight: paintingHeight(isEmpty: recent.isEmpty),
                    isShortScreen: viewport.height > 0 && viewport.height < Self.shortScreen,
                    headerHeight: $headerHeight,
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
        let chosen = Artworks.artwork(on: services.today, in: collection)
        guard chosen != artwork else { return }
        artwork = chosen
        painting = chosen.flatMap { Artworks.imageURL(of: $0) }.flatMap { UIImage(contentsOfFile: $0.path) }
    }
}

struct DailyCard: View {
    enum State {
        case open
        case toListen
        case discovered
    }

    let day: LocalDay
    let work: WorkSummary?
    let isLoaded: Bool
    let state: State?
    let toggleToListen: () -> Void
    let artwork: Artwork?
    let painting: UIImage?
    let paintingHeight: CGFloat
    let isShortScreen: Bool
    @Binding var headerHeight: CGFloat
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
                headerHeight = $0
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
                    Text(title.main)
                        .font(
                            .custom(
                                TextStyle.workTitle.postScriptName, size: isShortScreen ? 30 : 39,
                                relativeTo: .largeTitle)
                        )
                        .tracking(TextStyle.workTitle.tracking)
                        .fixedSize(horizontal: false, vertical: true)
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
                .frame(height: paintingHeight)
                .overlay {
                    if let painting {
                        Image(uiImage: painting).resizable().scaledToFill()
                    }
                }
                .clipped()
                .accessibilityElement()
                .accessibilityLabel(artwork.altText)
                .accessibilityAddTraits(.isImage)
            Button(action: showArtwork) {
                HStack(spacing: Spacing.xSmall) {
                    Text(artwork.artist).textStyle(.meta)
                    Text("·").textStyle(.meta).accessibilityHidden(true)
                    Text(artwork.shortTitle)
                        .font(.custom("Lora-Italic", size: 15, relativeTo: .subheadline))
                        .lineLimit(1)
                    Spacer(minLength: Spacing.small)
                    Image(systemName: "info.circle").font(.system(size: 18, weight: .light))
                }
                .foregroundStyle(Palette.paper)
                .padding(.horizontal, Spacing.large)
                .frame(minHeight: HomeView.captionHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows the painting, its details and credits")
            .accessibilityIdentifier("artwork-caption")
        }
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
