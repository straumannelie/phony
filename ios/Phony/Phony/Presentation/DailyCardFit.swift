import Foundation

nonisolated struct DailyCardFit: Equatable, Sendable {
    static let readablePainting: CGFloat = 120
    static let readableTitle: CGFloat = 44

    let painting: CGFloat
    let maximumTitle: CGFloat?

    init(naturalPainting: CGFloat) {
        painting = naturalPainting
        maximumTitle = nil
    }

    init(naturalPainting: CGFloat, available: CGFloat, title: CGFloat) {
        let readable = min(Self.readablePainting, naturalPainting)
        painting = min(max(available - title, readable), naturalPainting)
        maximumTitle = max(available - readable, Self.readableTitle)
    }
}
