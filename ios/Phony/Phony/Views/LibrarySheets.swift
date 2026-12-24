import SwiftData
import SwiftUI

struct GivenNameSheet: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State var givenName: String
    @State private var failure: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.small) {
                TextField("First name", text: $givenName, prompt: Text("First name").foregroundStyle(Palette.secondary))
                    .font(.custom("Lora-Regular", size: 25, relativeTo: .title2))
                    .foregroundStyle(Palette.ink)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($isFocused)
                    .onSubmit(save)
                    .frame(minHeight: Layout.minimumHit)
                    .accessibilityIdentifier("given-name")
                Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
                Text("Shown at the top of your Library. Leave it empty to show the title alone.")
                    .textStyle(.meta)
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.xLarge)
            .padding(.top, Spacing.medium)
            .background(Palette.paper)
            .navigationTitle("Your First Name")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SheetToolbar(cancel: { dismiss() }, save: save) }
            .task { isFocused = true }
        }
        .tint(Palette.blue)
        .presentationDetents([.height(230)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
        .saveFailureAlert($failure)
    }

    private func save() {
        failure = services.save { try $0.setGivenName(givenName) }
        if failure == nil {
            dismiss()
        }
    }
}

struct SheetToolbar: ToolbarContent {
    let cancel: () -> Void
    let save: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(action: cancel) { Image(systemName: "xmark") }
                .accessibilityLabel("Cancel")
                .accessibilityIdentifier("sheet-cancel")
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(action: save) { Image(systemName: "checkmark") }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel("Save")
                .accessibilityIdentifier("sheet-save")
        }
    }
}

extension View {
    func saveFailureAlert(_ failure: Binding<String?>) -> some View {
        alert(
            "Could not save",
            isPresented: Binding {
                failure.wrappedValue != nil
            } set: { _ in
                failure.wrappedValue = nil
            }
        ) {
            Button("OK") {}
        } message: {
            Text("Your changes are kept here. Try again. \(failure.wrappedValue ?? "")")
        }
    }
}

struct FavoriteComposersSheet: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @Query private var topEntries: [TopComposerEntry]
    @State private var draft = TopComposersDraft()
    @State private var failure: String?

    var body: some View {
        let topIDs = topEntries.orderedComposerIDs
        FavoriteComposersEditor(composers: $draft.composers) {
            heading
        } decorate: { list in
            list
                .navigationTitle("Favorite Composers")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { SheetToolbar(cancel: { dismiss() }, save: save) }
        }
        .onChange(of: topIDs, initial: true) {
            draft.receive(storedIDs: topIDs, composers: services.composers(ids: topIDs))
        }
        .presentationDetents([.fraction(0.7), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
        .saveFailureAlert($failure)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.xSmall) {
                Text("My Top 4").textStyle(.heading).foregroundStyle(Palette.blue)
                FavoriteStar().accessibilityHidden(true)
            }
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func save() {
        let result = services.saveTopComposers(&draft) { store, draft in
            try store.setTopComposers(draft.composers.map(\.id), replacing: draft.storedIDs)
        }
        failure = result.failure
        if result == .saved {
            dismiss()
        }
    }
}

struct FavoriteComposersEditor<Heading: View, Decorated: View>: View {
    @Binding var composers: [Composer]
    @ViewBuilder let heading: () -> Heading
    @ViewBuilder let decorate: (AnyView) -> Decorated
    @State private var path: [Int] = []

    var body: some View {
        NavigationStack(path: $path) {
            decorate(AnyView(list))
                .navigationDestination(for: Int.self) { position in
                    ComposerPicker(
                        replaced: composers.indices.contains(position) ? composers[position] : nil,
                        excluded: Set(composers.map(\.id)),
                        choose: { place($0, at: position) },
                        remove: { remove(at: position) }
                    )
                }
        }
        .tint(Palette.blue)
    }

    private var list: some View {
        List {
            heading()
                .favoriteListRow()
                .listRowSeparator(.hidden)
            ForEach(Array(composers.enumerated()), id: \.element.id) { index, composer in
                Button {
                    path = [index]
                } label: {
                    FavoriteComposerRow(composer: composer)
                }
                .accessibilityLabel(composer.completeName)
                .accessibilityValue("Position \(index + 1)")
                .accessibilityHint("Replaces this composer")
                .accessibilityIdentifier("top-\(index + 1)")
            }
            .onMove { composers.move(fromOffsets: $0, toOffset: $1) }
            .favoriteListRow()
            if composers.count < TopComposers.limit {
                Button {
                    path = [composers.count]
                } label: {
                    HStack(spacing: Spacing.medium) {
                        Image(systemName: "plus").frame(width: 55, height: 55).overlay {
                            Rectangle().strokeBorder(Palette.rule, lineWidth: Layout.rule)
                        }
                        .accessibilityHidden(true)
                        Text("Add a composer").textStyle(.ui)
                    }
                    .foregroundStyle(Palette.blue)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("top-add")
                .favoriteListRow()
            }
            Text(composers.isEmpty ? "Choose up to four composers." : "Tap a name to replace it. Drag to reorder.")
                .textStyle(.meta)
                .foregroundStyle(Palette.secondary)
                .padding(.top, Spacing.xSmall)
                .favoriteListRow()
                .listRowSeparator(.hidden)
        }
        .buttonStyle(.plain)
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
        .background(Palette.paper)
    }

    private func place(_ composer: Composer, at position: Int) {
        if composers.indices.contains(position) {
            composers[position] = composer
        } else {
            composers.append(composer)
        }
        path = []
    }

    private func remove(at position: Int) {
        path = []
        if composers.indices.contains(position) {
            composers.remove(at: position)
        }
    }
}

extension View {
    fileprivate func favoriteListRow() -> some View {
        listRowInsets(
            EdgeInsets(top: Spacing.xSmall, leading: Spacing.xLarge, bottom: Spacing.xSmall, trailing: Spacing.large)
        )
        .listRowBackground(Palette.paper)
        .listRowSeparatorTint(Palette.rule)
    }
}

struct FavoriteComposerRow: View {
    let composer: Composer

    var body: some View {
        let name = ComposerName(composer)
        HStack(spacing: Spacing.medium) {
            Portrait(composer: composer, showsPlaceholderText: false).frame(width: 55, height: 55)
            VStack(alignment: .leading, spacing: 0) {
                if let given = name.given {
                    Text(given).font(.custom("Lora-Italic", size: 15.5, relativeTo: .subheadline))
                        .tracking(-0.3)
                        .foregroundStyle(Palette.blue)
                }
                WordFittingText(
                    text: name.family, fontName: "Lora-Regular", sizes: [22, 19, 17, 15], tracking: -0.032,
                    relativeTo: .title3
                )
                .foregroundStyle(Palette.ink)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }
}

struct ComposerPicker: View {
    @Environment(AppServices.self) private var services
    let replaced: Composer?
    let excluded: Set<String>
    let choose: (Composer) -> Void
    let remove: () -> Void
    @State private var all: [Composer] = []
    @State private var found: [Composer]?
    @State private var query = ""
    @FocusState private var isSearching: Bool

    var body: some View {
        VStack(spacing: 0) {
            SearchField(
                prompt: "Search composers", text: $query, isFocused: $isSearching, identifier: "top-composer-search"
            )
            .padding(.horizontal, Spacing.xLarge)
            .padding(.vertical, Spacing.small)
            List {
                if let replaced, found == nil {
                    Button("Remove \(replaced.name) from My Top 4", role: .destructive, action: remove)
                        .textStyle(.ui)
                        .foregroundStyle(Palette.sanguine)
                        .accessibilityIdentifier("top-remove")
                        .favoriteListRow()
                }
                ForEach((found ?? all).filter { !excluded.contains($0.id) }) { composer in
                    Button {
                        choose(composer)
                    } label: {
                        FavoriteComposerRow(composer: composer)
                    }
                    .accessibilityLabel(composer.completeName)
                    .favoriteListRow()
                }
                if found?.isEmpty == true {
                    Text("No composer found.")
                        .textStyle(.ui)
                        .foregroundStyle(Palette.secondary)
                        .favoriteListRow()
                        .listRowSeparator(.hidden)
                }
            }
            .buttonStyle(.plain)
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Palette.paper)
        .navigationTitle(replaced.map { "Replace \($0.name)" } ?? "Add a Composer")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            all = services.read([]) { try $0.composers() }
        }
        .task(id: query) {
            let text = query
            found =
                text.allSatisfy(\.isWhitespace) ? nil : services.read([]) { try $0.searchComposers(text, limit: 60) }
        }
    }
}
