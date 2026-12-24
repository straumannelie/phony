import SwiftUI

struct DiscoveryEditor: View {
    @Environment(AppServices.self) private var services
    @Environment(\.pageMargin) private var margin
    let workID: String
    let close: (() -> Void)?
    let finish: () -> Void
    let saved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var work: Work?
    @State private var isEditing = false
    @State private var draft: DiscoveryDraft?
    @State private var initial: DiscoveryDraft?
    @State private var discard: (() -> Void)?
    @State private var isPickingDate = false
    @State private var isSaving = false
    @State private var failure: String?
    @State private var isConfirmingRemoval = false

    var body: some View {
        ScrollView {
            if let work, let draft = Binding($draft) {
                VStack(alignment: .leading, spacing: 0) {
                    EditorHeader(summary: work.summary)
                    RatingGrid(rating: draft.wrappedValue.rating) { draft.wrappedValue.choose($0) }
                        .padding(.top, Spacing.large)
                    rule(Palette.blue)
                    dateRow(draft)
                    rule(Palette.rule)
                    Toggle(isOn: draft.heardLive) {
                        Text("Heard in concert").textStyle(.ui).foregroundStyle(Palette.ink)
                    }
                    .tint(Palette.sanguine)
                    .padding(.vertical, Spacing.medium)
                    rule(Palette.blue)
                    movements(work, draft)
                    noteField(draft)
                    if isEditing {
                        removal
                    }
                }
                .padding(.horizontal, margin)
                .padding(.bottom, Spacing.xHuge)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.paper)
        .navigationTitle(isEditing ? "Edit Discovery" : "New Discovery")
        .navigationBarTitleDisplayMode(.inline)
        .opaqueNavigationBar()
        .toolbar {
            if let close {
                ToolbarItem(placement: .cancellationAction) {
                    CloseButton { leave(close) }
                }
            } else if hasChanges {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back", systemImage: "chevron.backward") { leave { dismiss() } }
                        .labelStyle(.iconOnly)
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(draft == nil || isSaving)
            }
        }
        .navigationBarBackButtonHidden(close == nil && hasChanges)
        .interactiveDismissDisabled(hasChanges)
        .background { SheetDismissAttempt { leave(finish) } }
        .alert("Discard your changes?", isPresented: isConfirmingDiscard) {
            Button("Discard", role: .destructive) { discard?() }
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text("What you entered has not been saved.")
        }
        .alert("Could not save", isPresented: isShowingFailure) {
            Button("OK") {}
        } message: {
            Text("Your entry is kept. Try again. \(failure ?? "")")
        }
        .task(id: workID) {
            guard draft == nil else { return }
            work = services.read(nil) { try $0.work(id: workID) }
            let values = services.recordValues(workID: workID)
            isEditing = values?.isDiscovered ?? false
            draft = DiscoveryDraft(values: values, now: .now, timeZone: .current)
            initial = draft
        }
    }

    private var isShowingFailure: Binding<Bool> {
        Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
    }

    private var isConfirmingDiscard: Binding<Bool> {
        Binding(get: { discard != nil }, set: { if !$0 { discard = nil } })
    }

    private var hasChanges: Bool {
        guard let draft, let initial else { return false }
        return draft.hasChanges(since: initial, in: .current)
    }

    private func leave(_ exit: @escaping () -> Void) {
        if hasChanges {
            discard = exit
        } else {
            exit()
        }
    }

    private func rule(_ colour: Color) -> some View {
        Rectangle().fill(colour).frame(height: Layout.rule).accessibilityHidden(true)
    }

    @ViewBuilder
    private func dateRow(_ draft: Binding<DiscoveryDraft>) -> some View {
        HStack(spacing: Spacing.small) {
            Text("Discovery date").textStyle(.ui).foregroundStyle(Palette.ink)
            Spacer()
            if draft.wrappedValue.hasDate {
                Button(Self.label(for: draft.wrappedValue.date)) {
                    withAnimation { isPickingDate.toggle() }
                }
                .accessibilityIdentifier("discovery-date")
                .accessibilityHint("Choose the discovery date")
                Rectangle().fill(Palette.rule).frame(width: Layout.rule, height: 26)
                Button {
                    isPickingDate = false
                    draft.wrappedValue.removeDate()
                } label: {
                    Image(systemName: "xmark")
                }
                .frame(minWidth: Layout.minimumHit, minHeight: Layout.minimumHit)
                .accessibilityLabel("Remove date")
            } else {
                Button("Add date") {
                    draft.wrappedValue.addDate(now: .now)
                }
            }
        }
        .textStyle(.ui)
        .foregroundStyle(Palette.blue)
        .frame(minHeight: 56)
        if draft.wrappedValue.hasDate && isPickingDate {
            DatePicker("Discovery date", selection: chosenDate(draft), in: ...Date.now, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(Palette.sanguine)
        }
    }

    private func chosenDate(_ draft: Binding<DiscoveryDraft>) -> Binding<Date> {
        Binding(get: { draft.wrappedValue.date }, set: { draft.wrappedValue.choose($0, now: .now) })
    }

    @ViewBuilder
    private func movements(_ work: Work, _ draft: Binding<DiscoveryDraft>) -> some View {
        let movements = DiscoveryDraft.movements(of: work, values: services.recordValues(workID: workID))
        if !movements.isEmpty {
            Text("Favorite Movements")
                .textStyle(.heading)
                .foregroundStyle(Palette.blue)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, Spacing.xLarge)
                .padding(.bottom, Spacing.small)
            ForEach(movements, id: \.identity) { movement in
                let isFavourite = draft.wrappedValue.isFavourite(movement)
                let title = MovementTitle(movement.title)
                Button {
                    draft.wrappedValue.toggleFavourite(movement)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.medium) {
                        MovementNumeral(numeral: title.numeral ?? " ", isFavourite: isFavourite)
                            .frame(width: 40)
                        Text(title.text)
                            .textStyle(.prose)
                            .foregroundStyle(Palette.ink)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, Spacing.xSmall)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    [title.numeral.map { "Movement \($0)" }, title.text].compactMap(\.self).joined(separator: ", ")
                )
                .accessibilityValue(isFavourite ? "Favorite" : "")
                .accessibilityAddTraits(isFavourite ? .isSelected : [])
            }
            rule(Palette.blue).padding(.top, Spacing.medium)
        }
    }

    private func noteField(_ draft: Binding<DiscoveryDraft>) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Image(systemName: "pencil")
                .foregroundStyle(Palette.sanguine)
                .accessibilityHidden(true)
            TextField(
                "Add a note…", text: draft.note, prompt: Text("Add a note…").foregroundStyle(Palette.secondary),
                axis: .vertical
            )
            .textStyle(.prose)
            .foregroundStyle(Palette.ink)
            .lineLimit(3...)
            .accessibilityIdentifier("discovery-note")
        }
        .padding(.vertical, Spacing.large)
    }

    private var removal: some View {
        VStack(alignment: .leading, spacing: 0) {
            rule(Palette.rule)
            Button("Remove from discoveries", role: .destructive) {
                isConfirmingRemoval = true
            }
            .textStyle(.ui)
            .foregroundStyle(Palette.sanguine)
            .frame(minHeight: 56)
            .confirmationDialog(
                "Remove this discovery?", isPresented: $isConfirmingRemoval, titleVisibility: .visible
            ) {
                Button("Remove discovery", role: .destructive, action: remove)
            } message: {
                Text("Its date, rating, note and “Heard in concert” will be erased.")
            }
        }
        .padding(.top, Spacing.xLarge)
    }

    private func save() {
        guard let draft, let initial, !isSaving else { return }
        isSaving = true
        let details = draft.details(in: .current)
        let opening = initial.details(in: .current)
        failure = services.save { try $0.saveDiscovery(workID: workID, details: details, since: opening) }
        if failure == nil {
            saved()
        } else {
            isSaving = false
        }
    }

    private func remove() {
        failure = services.save { try $0.removeDiscovery(workID: workID) }
        if failure == nil {
            finish()
        }
    }

    static func label(for date: Date) -> String {
        Calendar.current.isDateInToday(date) ? "Today" : date.formatted(.dateTime.day().month(.wide).year())
    }
}

struct EditorHeader: View {
    let summary: WorkSummary

    var body: some View {
        let title = summary.displayTitle
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Rectangle().fill(Palette.blue).frame(height: Layout.titleRule)
                .padding(.bottom, Spacing.medium)
            Text(summary.composerFullName)
                .textStyle(.byline)
                .foregroundStyle(Palette.blue)
            Text(title.main)
                .textStyle(.workTitle)
                .foregroundStyle(Palette.blue)
                .fixedSize(horizontal: false, vertical: true)
            if title.key != nil || title.reference != nil {
                HStack(spacing: Spacing.small) {
                    if let key = title.key {
                        Text("in \(key)").textStyle(.byline)
                    }
                    if title.key != nil && title.reference != nil {
                        Rectangle().fill(Palette.rule).frame(width: Layout.rule, height: 22)
                    }
                    if let reference = title.reference {
                        Text(reference).textStyle(.prose)
                    }
                }
                .foregroundStyle(Palette.blue)
            }
            if let nickname = title.quotedNickname {
                Text(nickname).textStyle(.byline).foregroundStyle(Palette.blue)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Rectangle().fill(Palette.blue).frame(height: Layout.titleRule)
                .padding(.top, Spacing.medium)
        }
        .padding(.top, Spacing.xSmall)
        .accessibilityElement(children: .combine)
    }
}

struct RatingGrid: View {
    let rating: Rating?
    let choose: (Rating) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("My Rating")
                .textStyle(.heading)
                .foregroundStyle(Palette.blue)
                .accessibilityAddTraits(.isHeader)
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    cell(.notForMe)
                    divider
                    cell(.enjoyedIt)
                }
                GridRow {
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).padding(.horizontal, Spacing.large)
                    Color.clear.frame(width: Layout.rule, height: Layout.rule)
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).padding(.horizontal, Spacing.large)
                }
                GridRow {
                    cell(.lovedIt)
                    divider
                    cell(.masterpiece)
                }
            }
            .padding(.bottom, Spacing.large)
        }
    }

    private var divider: some View {
        Rectangle().fill(Palette.rule).frame(width: Layout.rule).padding(.vertical, Spacing.xSmall)
    }

    private func cell(_ choice: Rating) -> some View {
        Button {
            choose(choice)
        } label: {
            Group {
                if rating == choice {
                    RatingMark(rating: choice)
                } else {
                    Text(choice.label).textStyle(.workRow).foregroundStyle(Palette.blue)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(choice.label)
        .accessibilityValue(rating == choice ? "Selected" : "")
        .accessibilityAddTraits(rating == choice ? .isSelected : [])
    }
}
