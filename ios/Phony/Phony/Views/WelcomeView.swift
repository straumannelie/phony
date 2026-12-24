import SwiftData
import SwiftUI

struct WelcomeGate: View {
    @Query private var profiles: [Profile]
    @State private var isClosed = false

    var body: some View {
        Group {
            if profiles.isEmpty && !isClosed {
                WelcomeView()
            } else {
                RootView()
            }
        }
        .onChange(of: profiles.isEmpty, initial: true) {
            if !profiles.isEmpty {
                isClosed = true
            }
        }
    }
}

struct WelcomeView: View {
    @Environment(AppServices.self) private var services
    @Query private var topEntries: [TopComposerEntry]
    @State private var welcome = Welcome()
    @State private var failure: String?

    var body: some View {
        let topIDs = topEntries.orderedComposerIDs
        VStack(spacing: 0) {
            Masthead()
                .zIndex(1)
            switch welcome.page {
            case .name:
                WelcomeName(
                    givenName: $welcome.givenName, canContinue: welcome.canContinue,
                    next: { welcome.leaveNamePage(keepingName: true) },
                    skip: { welcome.leaveNamePage(keepingName: false) }
                )
            case .composers:
                WelcomeComposers(
                    composers: $welcome.top.composers, canContinue: welcome.canContinue,
                    next: { finish(topComposers: welcome.top.composers.map(\.id)) }, skip: { finish(topComposers: nil) }
                )
            }
        }
        .background(Palette.paper)
        .task(id: topIDs) {
            welcome.top.receive(storedIDs: topIDs, composers: services.composers(ids: topIDs))
        }
        .saveFailureAlert($failure)
    }

    private func finish(topComposers: [String]?) {
        let name = welcome.keptName
        failure =
            services.saveTopComposers(&welcome.top) { store, draft in
                try store.completeWelcome(givenName: name, topComposers: topComposers, replacing: draft.storedIDs)
            }
            .failure
    }
}

struct WelcomeName: View {
    @Binding var givenName: String
    let canContinue: Bool
    let next: () -> Void
    let skip: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) {
                WelcomeTitle(text: "What should we call you?")
                VStack(alignment: .leading, spacing: Spacing.small) {
                    TextField(
                        "First name", text: $givenName, prompt: Text("First name").foregroundStyle(Palette.secondary)
                    )
                    .font(.custom("Lora-Regular", size: 25, relativeTo: .title2))
                    .foregroundStyle(Palette.ink)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.continue)
                    .focused($isFocused)
                    .onSubmit {
                        if canContinue {
                            next()
                        }
                    }
                    .frame(minHeight: Layout.minimumHit)
                    .accessibilityIdentifier("welcome-name")
                    Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
                    Text("Shown at the top of your Library, where you can change it.")
                        .textStyle(.meta)
                        .foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, Spacing.xLarge)
            .padding(.top, Spacing.huge)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            WelcomeActions(canContinue: canContinue, next: next, skip: skip)
        }
        .tint(Palette.blue)
    }
}

struct WelcomeComposers: View {
    @Binding var composers: [Composer]
    let canContinue: Bool
    let next: () -> Void
    let skip: () -> Void

    var body: some View {
        FavoriteComposersEditor(composers: $composers) {
            WelcomeTitle(text: "Your four favorite composers")
                .padding(.top, Spacing.xxLarge)
                .padding(.bottom, Spacing.small)
        } decorate: { list in
            list
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    WelcomeActions(canContinue: canContinue, next: next, skip: skip)
                }
        }
    }
}

struct WelcomeTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.custom("Lora-Regular", size: 34, relativeTo: .largeTitle))
            .tracking(-1.2)
            .foregroundStyle(Palette.blue)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct WelcomeActions: View {
    let canContinue: Bool
    let next: () -> Void
    let skip: () -> Void

    var body: some View {
        VStack(spacing: Spacing.xxSmall) {
            FramedButton(title: "Continue", action: next)
                .disabled(!canContinue)
                .accessibilityIdentifier("welcome-continue")
            Button(action: skip) {
                Text("Skip")
                    .textStyle(.ui)
                    .foregroundStyle(Palette.blue)
                    .frame(maxWidth: .infinity, minHeight: Layout.minimumHit)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("welcome-skip")
        }
        .padding(.horizontal, Spacing.xLarge)
        .padding(.vertical, Spacing.small)
        .background(Palette.paper)
    }
}
