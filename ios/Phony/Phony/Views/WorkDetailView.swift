import SwiftData
import SwiftUI

struct WorkDetailView: View {
    let services: AppServices
    let adding: AddPresenter
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    private let workID: String
    @State private var work: Work?

    init(workID: String, services: AppServices, adding: AddPresenter) {
        self.workID = workID
        self.services = services
        self.adding = adding
        _records = Query(filter: #Predicate<WorkRecord> { $0.workID == workID })
    }

    private var values: WorkRecordValues? {
        WorkRecordMerge.merge(records.map(\.values))?.kept
    }

    var body: some View {
        let values = values
        let isDiscovered = values?.isDiscovered == true
        ScrollView {
            if let work {
                VStack(alignment: .leading, spacing: 0) {
                    thickRule
                    WorkTitlePage(work: work, rating: isDiscovered ? values?.rating : nil)
                        .padding(.vertical, Spacing.large)
                    thickRule
                    if let target = work.redirectTo {
                        NavigationLink(value: Route.work(target)) {
                            HStack {
                                Text("Merged into another catalogue entry")
                                Image(systemName: "chevron.right").accessibilityHidden(true)
                            }
                            .textStyle(.ui)
                            .foregroundStyle(Palette.blue)
                            .frame(minHeight: Layout.minimumHit)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, Spacing.small)
                    }
                    WorkMovements(
                        movements: DiscoveryDraft.movements(of: work, values: values),
                        favourites: Set((values?.favouriteMovements ?? []).map(\.identity))
                    )
                    if let values, isDiscovered {
                        DiscoveryNote(values: values)
                            .padding(.top, Spacing.large)
                    } else {
                        markAsDiscovered
                    }
                    ruleLine.padding(.top, Spacing.large)
                    ExternalSearchLinks(composer: work.summary.composerFullName, title: work.summary.title)
                        .padding(.top, Spacing.medium)
                }
                .padding(.horizontal, margin)
                .padding(.bottom, Spacing.xHuge)
            }
        }
        .background(Palette.paper)
        .navigationTitle(work?.summary.displayTitle.main ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1) }
            ToolbarItem(placement: .topBarTrailing) { toListenButton(values, showsTitle: !isDiscovered) }
                .sharedBackgroundVisibility(.hidden)
            if isDiscovered {
                ToolbarItem(placement: .topBarTrailing) { editButton }
                    .sharedBackgroundVisibility(.hidden)
            }
        }
        .task(id: workID) {
            work = services.read(nil) { try $0.work(id: workID) }
        }
    }

    private var thickRule: some View {
        Rectangle().fill(Palette.blue).frame(height: Layout.titleRule).accessibilityHidden(true)
    }

    private var ruleLine: some View {
        Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
    }

    private var markAsDiscovered: some View {
        VStack(spacing: 0) {
            Button {
                adding.present(.work(workID))
            } label: {
                HStack(spacing: Spacing.small) {
                    Image(.tabAddSanguine).accessibilityHidden(true)
                    Text("Mark as Discovered").textStyle(.ui)
                }
                .foregroundStyle(Palette.blue)
                .frame(maxWidth: .infinity, minHeight: Layout.minimumHit)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, Spacing.medium)
            .accessibilityIdentifier("mark-as-discovered")
        }
    }

    private func toListenButton(_ values: WorkRecordValues?, showsTitle: Bool) -> some View {
        let isToListen = values?.isToListen == true
        return Button {
            services.write { try $0.setToListen(!isToListen, workID: workID) }
        } label: {
            HStack(spacing: Spacing.xSmall) {
                Image(systemName: isToListen ? "bookmark.fill" : "bookmark")
                if showsTitle {
                    Text("To Listen")
                }
            }
            .font(.custom("Inter-Regular", size: 17, relativeTo: .body))
            .foregroundStyle(isToListen ? Palette.sanguine : Palette.blue)
        }
        .accessibilityLabel("To Listen")
        .accessibilityValue(isToListen ? "On" : "Off")
        .accessibilityIdentifier("work-to-listen")
    }

    private var editButton: some View {
        Button {
            adding.present(.work(workID))
        } label: {
            HStack(spacing: Spacing.xSmall) {
                Image(systemName: "pencil").foregroundStyle(Palette.sanguine)
                Text("Edit").foregroundStyle(Palette.blue)
            }
            .font(.custom("Inter-Regular", size: 17, relativeTo: .body))
        }
        .accessibilityLabel("Edit")
        .accessibilityIdentifier("edit-discovery")
    }
}

struct WorkTitlePage: View {
    let work: Work
    let rating: Rating?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let title = work.summary.displayTitle
        let heading =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xSmall))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.medium))
        VStack(alignment: .leading, spacing: Spacing.medium) {
            heading {
                NavigationLink(value: Route.composer(work.summary.composerID)) {
                    Text(work.summary.composerFullName)
                        .font(.custom("Lora-Italic", size: 23, relativeTo: .title3))
                        .tracking(-0.5)
                        .foregroundStyle(Palette.blue)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
                .layoutPriority(1)
                .accessibilityHint("Opens the composer")
                if let rating {
                    if !typeSize.isAccessibilitySize {
                        Rectangle().fill(Palette.rule).frame(height: Layout.rule).frame(minWidth: 0)
                            .accessibilityHidden(true)
                    }
                    RatingMark(rating: rating, scale: 1.3).fixedSize()
                }
            }
            Text(title.main)
                .font(.custom("Lora-Regular", size: 44, relativeTo: .largeTitle))
                .tracking(-1.5)
                .foregroundStyle(Palette.blue)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("work-title")
            subtitleLine(title)
            if let nickname = title.quotedNickname {
                Text(nickname)
                    .font(.custom("Lora-Italic", size: 22, relativeTo: .title3))
                    .tracking(-0.5)
                    .foregroundStyle(Palette.blue)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("work-nickname")
            }
        }
    }

    @ViewBuilder
    private func subtitleLine(_ title: WorkTitle) -> some View {
        let italic = [work.summary.subtitle, title.key.map { "in \($0)" }].compactMap(\.self)
        let reference = title.reference
        let year = work.compositionYears
        if !italic.isEmpty || reference != nil || year != nil {
            HStack(alignment: .lastTextBaseline, spacing: Spacing.medium) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
                        parts(italic: italic, reference: reference, wraps: false)
                    }
                    VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                        parts(italic: italic, reference: reference, wraps: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let year {
                    Text(year).textStyle(.ui).foregroundStyle(Palette.ink).fixedSize()
                }
            }
        }
    }

    @ViewBuilder
    private func parts(italic: [String], reference: String?, wraps: Bool) -> some View {
        ForEach(Array(italic.enumerated()), id: \.offset) { index, text in
            if index > 0 && !wraps {
                separator
            }
            Text(text)
                .font(.custom("Lora-Italic", size: 25, relativeTo: .title2))
                .tracking(-0.6)
                .foregroundStyle(Palette.blue)
                .fixedSize(horizontal: !wraps, vertical: true)
        }
        if let reference {
            if !italic.isEmpty && !wraps {
                separator
            }
            Text(reference)
                .font(.custom("Lora-Regular", size: 22, relativeTo: .title3))
                .foregroundStyle(Palette.blue)
                .fixedSize(horizontal: !wraps, vertical: true)
        }
    }

    private var separator: some View {
        Rectangle().fill(Palette.rule).frame(width: Layout.rule, height: 26).alignmentGuide(.firstTextBaseline) {
            $0.height - 4
        }
    }
}

struct WorkMovements: View {
    let movements: [FavouriteMovement]
    let favourites: Set<String>

    var body: some View {
        if !movements.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Movements")
                    .font(.custom("Lora-Regular", size: 30, relativeTo: .title))
                    .tracking(-0.9)
                    .foregroundStyle(Palette.blue)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, Spacing.xLarge)
                    .padding(.bottom, Spacing.small)
                Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    ForEach(movements, id: \.identity) { movement in
                        row(movement)
                    }
                }
                .padding(.vertical, Spacing.medium)
                Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
            }
        }
    }

    private func row(_ movement: FavouriteMovement) -> some View {
        let title = MovementTitle(movement.title)
        let isFavourite = favourites.contains(movement.identity)
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
            MovementNumeral(numeral: title.numeral ?? " ", isFavourite: isFavourite)
                .frame(width: 44)
            Text(title.text)
                .textStyle(.workRow)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            [title.numeral.map { "Movement \($0)" }, title.text].compactMap(\.self).joined(separator: ", ")
        )
        .accessibilityValue(isFavourite ? "Favorite" : "")
    }
}

struct DiscoveryNote: View {
    let values: WorkRecordValues

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(alignment: .center, spacing: Spacing.medium) {
                if values.discoveryDay != nil {
                    DateMargin(day: values.discoveryDay, showsYear: true)
                    Rectangle().fill(Palette.rule).frame(width: Layout.rule).frame(maxHeight: 64)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    HStack(alignment: .center, spacing: Spacing.small) {
                        Text("Discovered").textStyle(.ui).foregroundStyle(Palette.blue)
                        DiscoveredDot().accessibilityHidden(true)
                    }
                    if values.heardLive {
                        Text("Heard in concert").textStyle(.ui).foregroundStyle(Palette.secondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("work-discovered")
            if let note = values.note {
                Text(note)
                    .font(.custom("Lora-Regular", size: 19, relativeTo: .body))
                    .tracking(-0.4)
                    .lineSpacing(3)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct ExternalSearchLinks: View {
    let composer: String
    let title: String

    var body: some View {
        HStack(spacing: Spacing.large) {
            Text("Search on").textStyle(.ui).foregroundStyle(Palette.secondary)
            Spacer(minLength: 0)
            if let url = ExternalSearch.spotify(composer: composer, title: title) {
                link("Spotify", url)
            }
            if let url = ExternalSearch.youtube(composer: composer, title: title) {
                link("YouTube", url)
            }
        }
    }

    private func link(_ name: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: Spacing.xxSmall) {
                Text(name)
                Image(systemName: "arrow.up.right").font(.system(size: 15, weight: .medium))
                    .accessibilityHidden(true)
            }
            .textStyle(.ui)
            .foregroundStyle(Palette.blue)
            .frame(minHeight: Layout.minimumHit)
        }
        .accessibilityLabel("Search on \(name)")
    }
}
