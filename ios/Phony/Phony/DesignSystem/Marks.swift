import SwiftUI

struct DiscoveredDot: View {
    var body: some View {
        Image(.markDiscovered)
            .renderingMode(.template)
            .resizable()
            .frame(width: Layout.markDot, height: Layout.markDot)
            .foregroundStyle(Palette.sanguine)
            .accessibilityLabel("Discovered")
    }
}

struct FavoriteStar: View {
    var size: CGFloat = 20

    var body: some View {
        Image(.markFavoriteComposer)
            .renderingMode(.template)
            .resizable()
            .frame(width: size, height: size)
            .foregroundStyle(Palette.sanguine)
            .accessibilityLabel("Favourite composer")
    }
}

struct ToListenMark: View {
    var height: CGFloat = 28

    var body: some View {
        Image(.markToListen)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .foregroundStyle(Palette.sanguine)
            .accessibilityHidden(true)
    }
}

struct MovementNumeral: View {
    let numeral: String
    let isFavourite: Bool

    var body: some View {
        Text(numeral)
            .textStyle(.prose)
            .foregroundStyle(Palette.blue)
            .frame(minWidth: 30, minHeight: 30)
            .overlay {
                if isFavourite {
                    Image(.markFavoriteMovement)
                        .renderingMode(.template)
                        .resizable()
                        .frame(width: 34, height: 34)
                        .foregroundStyle(Palette.sanguine)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(isFavourite ? "Movement \(numeral), favourite" : "Movement \(numeral)")
    }
}

struct RatingMark: View {
    let rating: Rating
    var scale: CGFloat = 1
    var ink = Palette.sanguine

    var body: some View {
        Text(verbatim: rating.label + PersonalNumber.overhang)
            .font(.custom(TextStyle.rating.postScriptName, size: TextStyle.rating.size * scale, relativeTo: .title3))
            .foregroundStyle(ink)
            .padding(.horizontal, rating == .masterpiece ? 8 * scale : 0)
            .padding(.vertical, rating == .masterpiece ? 4 * scale : 0)
            .background {
                if rating == .masterpiece {
                    Image(.markMasterpiece)
                        .renderingMode(.template)
                        .resizable()
                        .foregroundStyle(Palette.sanguine)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .bottom) {
                if rating == .lovedIt {
                    Image(.markUnderline)
                        .renderingMode(.template)
                        .resizable()
                        .frame(height: 6)
                        .foregroundStyle(Palette.sanguine)
                        .offset(y: 3)
                        .accessibilityHidden(true)
                }
            }
            .rotationEffect(.degrees(rating == .masterpiece ? -4 : 0))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(rating.label)
    }
}

struct Soundholes<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: Spacing.xLarge) {
            hole(.markSoundholeLeft)
            content()
            hole(.markSoundholeRight)
        }
    }

    private func hole(_ resource: ImageResource) -> some View {
        Image(resource)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(height: 38)
            .foregroundStyle(Palette.blue)
            .accessibilityHidden(true)
    }
}

#Preview("Marks") {
    VStack(alignment: .leading, spacing: 24) {
        HStack(spacing: 24) {
            DiscoveredDot()
            FavoriteStar()
            ToListenMark()
            MovementNumeral(numeral: "I", isFavourite: true)
            MovementNumeral(numeral: "II", isFavourite: false)
        }
        ForEach(Rating.allCases) { RatingMark(rating: $0) }
        Soundholes { Text("Statistics").textStyle(.sectionTitle).foregroundStyle(Palette.blue) }
    }
    .padding(23)
    .background(Palette.paper)
}
