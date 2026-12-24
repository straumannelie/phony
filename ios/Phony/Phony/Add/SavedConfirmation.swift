import SwiftUI

struct SavedConfirmation: View {
    let adding: AddPresenter

    var body: some View {
        ZStack {
            if adding.isShowingSaved {
                HStack(spacing: Spacing.xSmall) {
                    Image(systemName: "checkmark").accessibilityHidden(true)
                    Text("Saved")
                }
                .textStyle(.ui)
                .foregroundStyle(Palette.paper)
                .padding(.horizontal, Spacing.large)
                .padding(.vertical, Spacing.small)
                .background(Palette.blue, in: Capsule())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("saved-confirmation")
                .transition(.opacity)
            }
        }
        .padding(.bottom, 72)
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.25), value: adding.isShowingSaved)
        .task(id: adding.savedCount) {
            guard adding.isShowingSaved else { return }
            AccessibilityNotification.Announcement("Saved").post()
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled {
                adding.isShowingSaved = false
            }
        }
    }
}
