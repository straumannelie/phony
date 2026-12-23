import SwiftUI

struct Masthead: View {
    var isCompact = false
    @Environment(\.pageMargin) private var margin

    var body: some View {
        HStack(spacing: Spacing.large) {
            rule
            Image(.wordmark)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: isCompact ? 77 : 120)
                .foregroundStyle(Palette.paper)
                .accessibilityLabel("phony.")
                .accessibilityAddTraits(.isHeader)
            rule
        }
        .padding(.horizontal, margin + 2)
        .frame(maxWidth: .infinity)
        .frame(height: isCompact ? Layout.compactMastheadHeight : Layout.mastheadHeight)
        .background(Palette.blue.ignoresSafeArea(edges: .top))
        .animation(.easeOut(duration: 0.2), value: isCompact)
    }

    private var rule: some View {
        Rectangle()
            .fill(Palette.paper.opacity(0.85))
            .frame(height: 0.7)
            .accessibilityHidden(true)
    }
}

#Preview("Masthead") {
    VStack(spacing: 0) {
        Masthead()
        Masthead(isCompact: true).padding(.top, 24)
        Spacer()
    }
    .background(Palette.paper)
}
