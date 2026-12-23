import SwiftUI

struct Masthead: View {
    var compaction: CGFloat = 0
    @Environment(\.pageMargin) private var margin

    init(compaction: CGFloat) {
        self.compaction = min(max(compaction, 0), 1)
    }

    init(isCompact: Bool = false) {
        self.init(compaction: isCompact ? 1 : 0)
    }

    private func interpolate(_ open: CGFloat, _ compact: CGFloat) -> CGFloat {
        open + (compact - open) * compaction
    }

    var body: some View {
        HStack(spacing: Spacing.large) {
            rule
            Image(.wordmark)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: interpolate(120, 77))
                .foregroundStyle(Palette.paper)
                .accessibilityLabel("phony.")
                .accessibilityAddTraits(.isHeader)
            rule
        }
        .padding(.horizontal, margin + 2)
        .frame(maxWidth: .infinity)
        .frame(height: interpolate(Layout.mastheadHeight, Layout.compactMastheadHeight))
        .background(Palette.blue.ignoresSafeArea(edges: .top))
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
