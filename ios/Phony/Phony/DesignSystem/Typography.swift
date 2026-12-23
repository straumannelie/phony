import SwiftUI

enum TextStyle: CaseIterable {
    case libraryTitle
    case sectionTitle
    case workTitle
    case heading
    case workRow
    case prose
    case byline
    case smallCaps
    case ui
    case meta
    case month
    case dateDay
    case rating
    case personalNumber
    case statsNumber

    var postScriptName: String {
        switch self {
        case .libraryTitle: "CormorantGaramond-Regular"
        case .smallCaps: "CormorantGaramond-Bold"
        case .byline: "Lora-Italic"
        case .ui, .meta, .month: "Inter-Regular"
        case .rating, .personalNumber: "Caveat-Regular"
        case .sectionTitle, .workTitle, .heading, .workRow, .prose, .dateDay, .statsNumber: "Lora-Regular"
        }
    }

    var size: CGFloat {
        switch self {
        case .libraryTitle: 51
        case .sectionTitle: 40
        case .workTitle: 39
        case .heading: 23.5
        case .workRow: 21
        case .prose: 17
        case .byline: 17.5
        case .smallCaps: 19.8
        case .ui: 17
        case .meta: 14
        case .month: 11
        case .dateDay: 25
        case .rating: 22
        case .personalNumber: 28
        case .statsNumber: 72
        }
    }

    var tracking: CGFloat {
        switch self {
        case .libraryTitle: 3
        case .sectionTitle: -1.55
        case .workTitle: -1.5
        case .heading: -0.78
        case .workRow: -0.74
        case .prose: -0.35
        case .byline: -0.45
        case .smallCaps: 0.34
        case .ui: -0.3
        case .meta: -0.25
        case .month: 0.85
        case .dateDay: -0.5
        case .rating, .personalNumber: 0
        case .statsNumber: -3
        }
    }

    var relativeTo: Font.TextStyle {
        switch self {
        case .libraryTitle, .sectionTitle, .workTitle, .statsNumber: .largeTitle
        case .heading, .personalNumber, .dateDay: .title2
        case .workRow, .rating: .title3
        case .prose, .byline, .ui: .body
        case .smallCaps: .headline
        case .meta: .subheadline
        case .month: .caption2
        }
    }

    var font: Font {
        .custom(postScriptName, size: size, relativeTo: relativeTo)
    }
}

extension View {
    func textStyle(_ style: TextStyle) -> some View {
        font(style.font).tracking(style.tracking)
    }
}
