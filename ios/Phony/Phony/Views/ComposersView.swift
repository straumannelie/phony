import SwiftData
import SwiftUI

struct ComposersView: View {
    enum Mode {
        case gallery
        case list
    }

    @Environment(AppServices.self) private var services
    @Environment(\.pageMargin) private var margin
    @Query private var topEntries: [TopComposerEntry]
    @State private var all: [Composer] = []
    @State private var found: [Composer]?
    @State private var query = ""
    @State private var era: String?
    @State private var mode = Mode.gallery
    @State private var position: String?
    @FocusState private var isSearching: Bool

    private var topIDs: Set<String> { topEntries.composerIDs }

    private var sections: [ComposerSection] {
        ComposerSections.sections(all: all, found: found, era: era)
    }

    private var isFiltering: Bool { found != nil }

    var body: some View {
        let sections = sections
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    if sections.isEmpty {
                        Text(found == nil ? "" : "No composer found.")
                            .textStyle(.ui)
                            .foregroundStyle(Palette.secondary)
                            .padding(.top, Spacing.large)
                    }
                    ForEach(sections, id: \.title) { section in
                        SectionHeader(section.title, rule: .below)
                            .padding(.top, Spacing.large)
                            .padding(.bottom, mode == .gallery ? Spacing.xSmall : 0)
                        Group {
                            switch mode {
                            case .gallery: gallery(section.composers)
                            case .list: list(section.composers)
                            }
                        }
                        .scrollTargetLayout()
                    }
                }
                .padding(.leading, margin)
                .padding(.trailing, isFiltering ? margin : margin + Self.indexWidth)
                .padding(.bottom, Spacing.xHuge)
            }
            .scrollPosition(id: $position, anchor: .top)
            .scrollDismissesKeyboard(.immediately)
            .overlay(alignment: .trailing) {
                if !isFiltering && !sections.isEmpty {
                    AlphabetIndex(letters: ComposerSections.letters(in: sections), current: currentLetter(in: sections))
                    {
                        letter in
                        if let target = ComposerSections.target(for: letter, in: sections) {
                            reader.scrollTo(target.id, anchor: .top)
                        }
                    }
                    .padding(.trailing, 4)
                }
            }
        }
        .background(Palette.paper)
        .navigationTitle("Composers")
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if all.isEmpty {
                all = services.read([]) { try $0.composers() }
            }
        }
        .task(id: query) {
            let text = query
            found =
                text.allSatisfy(\.isWhitespace) ? nil : services.read([]) { try $0.searchComposers(text, limit: 60) }
        }
    }

    static let indexWidth: CGFloat = 18

    private func currentLetter(in sections: [ComposerSection]) -> String? {
        let composers = sections.flatMap(\.composers)
        guard let position, let composer = composers.first(where: { $0.id == position }) else {
            return composers.first.map(ComposerSections.initial)
        }
        return ComposerSections.initial(of: composer)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(alignment: .firstTextBaseline) {
                Text("Composers")
                    .textStyle(.sectionTitle)
                    .foregroundStyle(Palette.blue)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.small)
                eraMenu
            }
            HStack(spacing: Spacing.medium) {
                SearchField(
                    prompt: "Search composers", text: $query, isFocused: $isSearching, identifier: "composer-search")
                Button {
                    let anchor = position
                    mode = mode == .gallery ? .list : .gallery
                    position = anchor
                } label: {
                    Image(systemName: mode == .gallery ? "list.bullet" : "square.grid.2x2")
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(Palette.blue)
                        .frame(minWidth: Layout.minimumHit, minHeight: Layout.minimumHit)
                }
                .accessibilityLabel(mode == .gallery ? "Show as list" : "Show as gallery")
                .accessibilityIdentifier("composers-mode")
            }
        }
        .padding(.top, Spacing.large)
        .padding(.bottom, Spacing.small)
    }

    private var eraMenu: some View {
        Menu {
            Picker("Era", selection: $era) {
                Text("All Eras").tag(String?.none)
                ForEach(Eras.ordered(all), id: \.self) { era in
                    Text(era).tag(String?.some(era))
                }
            }
        } label: {
            HStack(spacing: Spacing.xxSmall) {
                Text(era ?? "All Eras")
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold))
            }
            .textStyle(.ui)
            .foregroundStyle(Palette.blue)
        }
        .accessibilityLabel("Era, \(era ?? "All Eras")")
    }

    private func gallery(_ composers: [Composer]) -> some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: Layout.portraitGap, alignment: .top),
                GridItem(.flexible(), spacing: Layout.portraitGap, alignment: .top),
            ],
            alignment: .leading,
            spacing: Spacing.xLarge
        ) {
            ForEach(composers) { composer in
                NavigationLink(value: Route.composer(composer.id)) {
                    ComposerCell(composer: composer, isFavourite: topIDs.contains(composer.id))
                }
                .buttonStyle(.plain)
                .id(composer.id)
            }
        }
        .padding(.top, Spacing.small)
    }

    private func list(_ composers: [Composer]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(composers) { composer in
                NavigationLink(value: Route.composer(composer.id)) {
                    ComposerRow(composer: composer, isFavourite: topIDs.contains(composer.id))
                }
                .buttonStyle(.plain)
                .id(composer.id)
            }
        }
    }
}

struct ComposerCell: View {
    let composer: Composer
    let isFavourite: Bool

    var body: some View {
        let name = ComposerName(composer)
        VStack(alignment: .leading, spacing: Spacing.xxSmall) {
            Portrait(composer: composer)
                .aspectRatio(1, contentMode: .fit)
                .padding(.bottom, Spacing.small)
            if let given = name.given {
                Text(given).textStyle(.ui).foregroundStyle(Palette.secondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                Text(name.family)
                    .font(.custom("Lora-Regular", size: 30, relativeTo: .title))
                    .tracking(-0.9)
                    .foregroundStyle(Palette.blue)
                    .fixedSize(horizontal: false, vertical: true)
                if isFavourite {
                    FavoriteStar(size: 22)
                }
            }
            if let years = composer.years {
                Text(years).textStyle(.ui).foregroundStyle(Palette.secondary)
            }
            if let epoch = composer.epoch {
                Text(epoch).textStyle(.byline).foregroundStyle(Palette.blue)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct ComposerRow: View {
    let composer: Composer
    let isFavourite: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: Spacing.large) {
                Portrait(composer: composer, showsPlaceholderText: false)
                    .frame(width: 80, height: 80)
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                        Text(composer.completeName)
                            .font(.custom("Lora-Regular", size: 25, relativeTo: .title2))
                            .tracking(-0.7)
                            .foregroundStyle(Palette.blue)
                            .fixedSize(horizontal: false, vertical: true)
                        if isFavourite {
                            FavoriteStar(size: 20)
                        }
                    }
                    HStack(spacing: Spacing.small) {
                        if let years = composer.years {
                            Text(years).textStyle(.ui).foregroundStyle(Palette.secondary)
                        }
                        if composer.years != nil && composer.epoch != nil {
                            Rectangle().fill(Palette.rule).frame(width: Layout.rule, height: 20)
                        }
                        if let epoch = composer.epoch {
                            Text(epoch).textStyle(.byline).foregroundStyle(Palette.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, Spacing.medium)
            Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct AlphabetIndex: View {
    let letters: [String]
    let current: String?
    let select: (String) -> Void

    var body: some View {
        VStack(spacing: 2) {
            ForEach(letters, id: \.self) { letter in
                Button(letter) { select(letter) }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(letter == current ? Palette.paper : Palette.blue)
                    .frame(width: ComposersView.indexWidth, height: 20)
                    .background {
                        if letter == current {
                            Circle().fill(Palette.blue).frame(width: 20, height: 20)
                        }
                    }
                    .accessibilityLabel("Composers starting with \(letter)")
            }
        }
    }
}
