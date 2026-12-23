import SwiftUI

struct SectionHeader<Accessory: View>: View {
    enum RulePosition {
        case above
        case below
    }

    let title: String
    var rule: RulePosition = .above
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            if rule == .above {
                line
            }
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .textStyle(.heading)
                    .foregroundStyle(Palette.blue)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.small)
                accessory()
                    .textStyle(.ui)
                    .foregroundStyle(Palette.blue)
            }
            if rule == .below {
                line
            }
        }
    }

    private var line: some View {
        Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
    }
}

extension SectionHeader where Accessory == EmptyView {
    init(_ title: String, rule: RulePosition = .above) {
        self.init(title: title, rule: rule) { EmptyView() }
    }
}

#Preview("Section headers") {
    VStack(alignment: .leading, spacing: 32) {
        SectionHeader("Activity")
        SectionHeader(title: "Essential Works", rule: .below) {
            HStack(spacing: 4) {
                Text("All Works")
                Image(systemName: "chevron.right").imageScale(.small)
            }
        }
    }
    .padding(23)
    .background(Palette.paper)
}
