import SwiftData
import SwiftUI

struct AddSearch: View {
    @Environment(AppServices.self) private var services
    @Environment(\.pageMargin) private var margin
    @Query(filter: #Predicate<WorkRecord> { $0.isDiscovered }) private var discovered: [WorkRecord]
    let close: () -> Void
    let select: (String) -> Void
    @State private var query = ""
    @State private var results: [WorkSummary] = []
    @FocusState private var isSearching: Bool

    private var discoveredIDs: Set<String> { Set(discovered.map(\.workID)) }

    var body: some View {
        VStack(spacing: 0) {
            SearchField(prompt: "Search works or composers", text: $query, isFocused: $isSearching)
                .padding(.horizontal, margin)
                .padding(.bottom, Spacing.large)
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).padding(.horizontal, margin)
            List {
                ForEach(results) { work in
                    Button {
                        isSearching = false
                        select(work.id)
                    } label: {
                        AddResultRow(work: work, isDiscovered: discoveredIDs.contains(work.id))
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: margin, bottom: 0, trailing: margin))
                    .listRowBackground(Palette.paper)
                    .listRowSeparatorTint(Palette.rule)
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                }
                if results.isEmpty && !query.allSatisfy(\.isWhitespace) {
                    Text("No work found for “\(query)”.")
                        .textStyle(.ui)
                        .foregroundStyle(Palette.secondary)
                        .listRowBackground(Palette.paper)
                        .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Palette.paper)
        .navigationTitle("Add a Discovery")
        .navigationBarTitleDisplayMode(.inline)
        .opaqueNavigationBar()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                CloseButton(action: close)
            }
        }
        .task {
            isSearching = true
        }
        .task(id: query) {
            results = services.read([]) { try $0.searchWorks(query, limit: 50) }
        }
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    var identifier = "add-search"

    var body: some View {
        HStack(spacing: Spacing.xSmall) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Palette.secondary))
                .textStyle(.ui)
                .foregroundStyle(Palette.ink)
                .focused(isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { isFocused.wrappedValue = false }
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button {
                    text = ""
                    isFocused.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Spacing.medium)
        .frame(minHeight: Layout.searchHeight)
        .background(Palette.control, in: Capsule())
    }
}

struct AddResultRow: View {
    let work: WorkSummary
    let isDiscovered: Bool

    private var title: String {
        let display = work.displayTitle
        let named = display.key.map { "\(display.main) in \($0)" } ?? display.main
        return [named, display.quotedNickname].compactMap(\.self).joined(separator: ", ")
    }

    var body: some View {
        HStack(spacing: Spacing.small) {
            VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                Text(title)
                    .textStyle(.workRow)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Spacing.small) {
                    Text(work.composerFullName)
                    if let reference = work.displayTitle.reference {
                        Rectangle().fill(Palette.rule).frame(width: Layout.rule, height: 18)
                        Text(reference)
                    }
                }
                .textStyle(.ui)
                .foregroundStyle(Palette.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isDiscovered {
                DiscoveredDot()
                Text("Edit").textStyle(.ui).foregroundStyle(Palette.blue)
            } else {
                Image(systemName: "chevron.right")
                    .foregroundStyle(Palette.secondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Spacing.medium)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(isDiscovered ? "Edit this discovery" : "Add this discovery")
    }
}
