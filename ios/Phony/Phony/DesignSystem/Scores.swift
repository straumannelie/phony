import SwiftUI

struct PianoMark: View {
    let composerID: String
    var height: CGFloat = 18

    var body: some View {
        Image(.tabHome)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .foregroundStyle(
                ScoreColour.ink(composerID: composerID) == ScoreColour.inkOnBlue ? Palette.paper : Palette.ink
            )
            .accessibilityHidden(true)
    }
}

private struct ScorePaper: ViewModifier {
    let composerID: String

    func body(content: Content) -> some View {
        content
            .foregroundStyle(Palette.scoreInk(composerID: composerID))
            .background(Palette.scorePaper(composerID: composerID))
            .overlay {
                if ScoreColour.needsOutline(composerID: composerID) {
                    Rectangle().strokeBorder(Palette.blue, lineWidth: Layout.rule)
                }
            }
    }
}

extension View {
    fileprivate func scorePaper(composerID: String) -> some View {
        modifier(ScorePaper(composerID: composerID))
    }
}

private struct InkRule: View {
    let composerID: String
    var opacity = 0.75

    var body: some View {
        Rectangle().fill(Palette.scoreInk(composerID: composerID).opacity(opacity)).accessibilityHidden(true)
    }
}

struct ScoreSpine: View {
    static let height: CGFloat = 44

    let work: WorkSummary
    let composerWidth: CGFloat

    var body: some View {
        let title = work.displayTitle
        HStack(spacing: 10) {
            PianoMark(composerID: work.composerID).frame(width: 22)
            HStack(spacing: 2) {
                InkRule(composerID: work.composerID).frame(width: Layout.rule)
                InkRule(composerID: work.composerID, opacity: 0.4).frame(width: Layout.rule)
            }
            .padding(.vertical, Spacing.xxSmall)
            .padding(.leading, -Spacing.xxSmall)
            WordFittingText(
                text: work.composerName, fontName: "Lora-Regular", sizes: [17, 15.5, 14, 12.5], tracking: -0.02
            )
            .frame(width: composerWidth)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    titleText(title.main).fixedSize()
                    Spacer(minLength: 0)
                    reference(title)
                }
                VStack(alignment: .leading, spacing: 2) {
                    titleText(title.main).fixedSize(horizontal: false, vertical: true)
                    reference(title)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, Spacing.xSmall)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: Self.height)
        .scorePaper(composerID: work.composerID)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(work.spokenLabel)
    }

    private func titleText(_ text: String) -> some View {
        Text(text).textStyle(.byline)
    }

    @ViewBuilder
    private func reference(_ title: WorkTitle) -> some View {
        if let reference = title.reference {
            Text(reference).textStyle(.meta).fixedSize()
        }
    }
}

struct ScoreCover: View {
    static let proportion: CGFloat = 282 / 190

    let work: WorkSummary
    let width: CGFloat

    var body: some View {
        let title = work.displayTitle
        let name = ComposerName(complete: work.composerFullName, short: work.composerName)
        VStack(alignment: .leading, spacing: 0) {
            if let given = name.given {
                Text(given).textStyle(.byline).fixedSize(horizontal: false, vertical: true)
            }
            WordFittingText(
                text: name.family, fontName: "CormorantGaramond-Regular", sizes: [32, 28, 25, 22, 19],
                relativeTo: .title, singleLineSizes: [32, 28, 25, 22]
            )
            InkRule(composerID: work.composerID).frame(height: Layout.rule).padding(.top, Spacing.xSmall)
            WordFittingText(
                text: title.main, fontName: "Lora-Regular", sizes: [22, 20, 18, 16], tracking: -0.03,
                relativeTo: .title3
            )
            .padding(.top, Spacing.large)
            if let key = title.key {
                Text("in \(key)").textStyle(.byline).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Spacing.xxSmall)
            }
            Spacer(minLength: Spacing.large)
            InkRule(composerID: work.composerID).frame(height: Layout.rule)
            HStack(alignment: .center, spacing: Spacing.xSmall) {
                if let reference = title.reference {
                    Text(reference).textStyle(.meta).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                PianoMark(composerID: work.composerID)
            }
            .padding(.top, Spacing.small)
        }
        .padding(.leading, 17)
        .padding(.trailing, 14)
        .padding(.top, Spacing.medium)
        .padding(.bottom, Spacing.medium)
        .frame(width: width)
        .frame(minHeight: width * Self.proportion, maxHeight: .infinity)
        .scorePaper(composerID: work.composerID)
        .overlay(alignment: .leading) {
            InkRule(composerID: work.composerID, opacity: 0.4).frame(width: Layout.rule).padding(.leading, 6)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(work.spokenLabel)
    }
}

struct ScoreSlip: View {
    let composerID: String
    let numeral: String

    var body: some View {
        VStack(spacing: 0) {
            InkRule(composerID: composerID).frame(height: Layout.rule)
            Text(numeral)
                .font(.custom("CormorantGaramond-Regular", fixedSize: 23))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            InkRule(composerID: composerID).frame(height: Layout.rule)
        }
        .padding(.vertical, 10)
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(width: 49, height: 68)
        .scorePaper(composerID: composerID)
        .overlay(alignment: .leading) {
            InkRule(composerID: composerID, opacity: 0.4).frame(width: Layout.rule).padding(.leading, 4)
        }
        .accessibilityHidden(true)
    }
}

extension WorkSummary {
    var spokenLabel: String {
        let title = displayTitle
        return [title.main, composerFullName, title.key, title.reference, title.nickname].compactMap(\.self).joined(
            separator: ", ")
    }
}

#Preview("Scores") {
    let works = [
        WorkSummary(
            id: "24527", composerID: "198", composerName: "Elgar", title: "Cello Concerto in E minor, op. 85",
            subtitle: nil, genre: "Orchestral", isPopular: true, isRecommended: true, keyTonic: "E", keyMode: "minor",
            references: [CatalogueReference(source: "op. 85", display: "Op. 85")], composerFullName: "Edward Elgar"),
        WorkSummary(
            id: "2797", composerID: "36", composerName: "Vaughan Williams",
            title: "Fantasia on a Theme by Thomas Tallis, for 2 string orchestras", subtitle: nil, genre: "Orchestral",
            isPopular: true, isRecommended: true, keyTonic: nil, keyMode: nil, references: [],
            composerFullName: "Ralph Vaughan Williams"),
    ]
    VStack(spacing: 20) {
        ForEach(works) { ScoreSpine(work: $0, composerWidth: 96) }
        HStack {
            ForEach(works) { ScoreCover(work: $0, width: 180) }
        }
        .fixedSize(horizontal: false, vertical: true)
        HStack {
            ScoreSlip(composerID: "198", numeral: "I")
            ScoreSlip(composerID: "36", numeral: "LXXXVIII")
        }
    }
    .padding(23)
    .background(Palette.paper)
}
