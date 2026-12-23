import SwiftUI

enum Layout {
    static let referenceWidth: CGFloat = 440
    static let homeFrame: CGFloat = 15
    static let portraitGap: CGFloat = 14
    static let coverGap: CGFloat = 14
    static let minimumHit: CGFloat = 44
    static let searchHeight: CGFloat = 46
    static let rule: CGFloat = 0.75
    static let titleRule: CGFloat = 3
    static let markDot: CGFloat = 8
    static let mastheadHeight: CGFloat = 77
    static let compactMastheadHeight: CGFloat = 47
    static let dateMarginWidth: CGFloat = 46

    static func margin(forWidth width: CGFloat) -> CGFloat {
        min(max(16, 0.052 * width), 23)
    }
}

enum Spacing {
    static let xxSmall: CGFloat = 4
    static let xSmall: CGFloat = 8
    static let small: CGFloat = 12
    static let medium: CGFloat = 16
    static let large: CGFloat = 20
    static let xLarge: CGFloat = 24
    static let xxLarge: CGFloat = 32
    static let huge: CGFloat = 40
    static let xHuge: CGFloat = 48
}

private struct PageMarginKey: EnvironmentKey {
    static let defaultValue: CGFloat = 20
}

extension EnvironmentValues {
    var pageMargin: CGFloat {
        get { self[PageMarginKey.self] }
        set { self[PageMarginKey.self] = newValue }
    }
}

struct PageMarginReader<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            content().environment(\.pageMargin, Layout.margin(forWidth: proxy.size.width))
        }
    }
}
