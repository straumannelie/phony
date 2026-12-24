import SwiftUI

struct WordFittingText: View {
    let text: String
    let fontName: String
    let sizes: [CGFloat]
    var tracking: CGFloat = 0
    var relativeTo = Font.TextStyle.body
    var alignment = HorizontalAlignment.leading
    var singleLineSizes: [CGFloat] = []

    private var words: [String] {
        text.replacing("-", with: "- ").split(separator: " ").map(String.init)
    }

    private enum Candidate: Hashable {
        case singleLine(CGFloat)
        case wrapped(CGFloat)
    }

    private var candidates: [Candidate] {
        singleLineSizes.map(Candidate.singleLine) + sizes.map(Candidate.wrapped)
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(candidates, id: \.self) { candidate in
                VStack(alignment: alignment, spacing: 0) {
                    switch candidate {
                    case .singleLine(let size): styled(text, size: size).fixedSize()
                    case .wrapped(let size): wrapped(size)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func wrapped(_ size: CGFloat) -> some View {
        ZStack {
            ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                styled(word, size: size).fixedSize()
            }
        }
        .frame(height: 0)
        .hidden()
        .accessibilityHidden(true)
        styled(text, size: size)
            .multilineTextAlignment(textAlignment)
            .fixedSize(horizontal: false, vertical: true)
            .frame(idealWidth: 0, maxWidth: .infinity, alignment: frameAlignment)
    }

    private var textAlignment: TextAlignment {
        switch alignment {
        case .trailing: .trailing
        case .center: .center
        default: .leading
        }
    }

    private var frameAlignment: Alignment {
        Alignment(horizontal: alignment, vertical: .center)
    }

    private func styled(_ text: String, size: CGFloat) -> some View {
        Text(text).font(.custom(fontName, size: size, relativeTo: relativeTo)).tracking(size * tracking)
    }
}
