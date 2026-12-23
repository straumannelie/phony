import Observation
import SwiftUI

@Observable
final class MastheadState {
    static let compactionDistance: CGFloat = 60

    var compaction: CGFloat = 0

    func follow(offset: CGFloat) {
        compaction = min(max(offset / Self.compactionDistance, 0), 1)
    }
}

struct MastheadStack<Root: View>: View {
    @State private var masthead = MastheadState()
    @ViewBuilder let root: () -> Root

    var body: some View {
        VStack(spacing: 0) {
            Masthead(compaction: masthead.compaction)
                .zIndex(1)
            NavigationStack {
                root()
            }
        }
        .background(Palette.paper)
        .environment(masthead)
    }
}

struct MastheadScroll: ViewModifier {
    @Environment(MastheadState.self) private var masthead
    @State private var offset: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, newOffset in
                offset = newOffset
                masthead.follow(offset: newOffset)
            }
            .onAppear { masthead.follow(offset: offset) }
    }
}

extension View {
    func compactsMasthead() -> some View {
        modifier(MastheadScroll())
    }
}
