import SwiftUI

struct LibraryPageTitle: View {
    enum Ornament {
        case oval
        case bookmark
        case dot
        case underline
        case soundholes
    }

    let title: String
    let ornament: Ornament
    var size: CGFloat = 40

    var body: some View {
        Group {
            switch ornament {
            case .oval:
                text
                    .padding(.horizontal, Spacing.huge)
                    .padding(.top, Spacing.small)
                    .padding(.bottom, Spacing.medium)
                    .background {
                        mark(.markMasterpiece).rotationEffect(.degrees(-1))
                    }
            case .bookmark:
                HStack(alignment: .top, spacing: Spacing.xSmall) {
                    text
                    ToListenMark().rotationEffect(.degrees(5)).padding(.top, 5)
                }
            case .dot:
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                    text
                    DiscoveredDot().accessibilityHidden(true)
                }
            case .underline:
                text.overlay(alignment: .bottom) {
                    mark(.markUnderline).frame(height: 7).padding(.trailing, -Spacing.xxSmall).offset(y: 3)
                }
            case .soundholes:
                ViewThatFits(in: .horizontal) {
                    Soundholes { text.fixedSize() }
                    text
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var text: some View {
        Text(title)
            .font(.custom("Lora-Regular", size: size, relativeTo: .largeTitle))
            .tracking(TextStyle.sectionTitle.tracking)
            .foregroundStyle(Palette.blue)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    private func mark(_ resource: ImageResource) -> some View {
        Image(resource)
            .renderingMode(.template)
            .resizable()
            .foregroundStyle(Palette.sanguine)
            .accessibilityHidden(true)
    }
}

struct RuledLine<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: Spacing.medium) {
            rule
            content().layoutPriority(1)
            rule
        }
        .frame(minHeight: Layout.minimumHit)
    }

    private var rule: some View {
        Rectangle().fill(Palette.blue).frame(height: Layout.rule).frame(minWidth: Spacing.small)
            .accessibilityHidden(true)
    }
}

struct PersonalNumber: View {
    static let overhang = "\u{2009}"

    let value: Int

    var body: some View {
        Text(verbatim: "\(value)\(Self.overhang)")
            .textStyle(.personalNumber)
            .foregroundStyle(Palette.sanguine)
            .accessibilityLabel("\(value)")
    }
}

struct PersonalCount: View {
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
            PersonalNumber(value: count)
            Text(count == 1 ? "work" : "works").textStyle(.ui).foregroundStyle(Palette.blue)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("personal-count")
    }
}

struct OrderMenu: View {
    @Binding var order: ListOrder

    var body: some View {
        Menu {
            Picker("Order", selection: $order) {
                ForEach(ListOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        } label: {
            HStack(spacing: Spacing.xSmall) {
                Text(order.rawValue)
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .medium))
            }
            .font(.custom("Inter-Regular", size: 17, relativeTo: .body))
            .foregroundStyle(Palette.blue)
            .frame(minHeight: Layout.minimumHit)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Order, \(order.rawValue)")
        .accessibilityIdentifier("list-order")
    }
}

struct UnderlinedAction: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.custom("Lora-Regular", size: 20, relativeTo: .title3))
                .tracking(-0.5)
                .foregroundStyle(Palette.blue)
                .overlay(alignment: .bottom) {
                    Image(.markUnderline)
                        .renderingMode(.template)
                        .resizable()
                        .frame(height: 5)
                        .foregroundStyle(Palette.sanguine)
                        .offset(y: 6)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: Layout.minimumHit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct EmptyPage<Action: View>: View {
    let title: String
    let message: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        VStack(spacing: Spacing.medium) {
            Text(title)
                .font(.custom("Lora-Regular", size: 27, relativeTo: .title2))
                .tracking(-0.8)
                .foregroundStyle(Palette.blue)
            Text(message)
                .textStyle(.ui)
                .lineSpacing(3)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            action().padding(.top, Spacing.large)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 290)
        .frame(maxWidth: .infinity)
    }
}
