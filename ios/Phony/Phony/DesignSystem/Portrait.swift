import SwiftUI
import UIKit

struct Portrait: View {
    let composer: Composer
    var showsPlaceholderText = true
    @State private var image: UIImage?
    @State private var isMissing = false

    var body: some View {
        Color.clear
            .overlay(alignment: .top) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    placeholder
                }
            }
            .clipped()
            .accessibilityElement()
            .accessibilityLabel("Portrait of \(composer.completeName)")
            .accessibilityAddTraits(.isImage)
            .task(id: composer.portraitURL) { await load() }
    }

    private var placeholder: some View {
        ZStack {
            Palette.control
            if isMissing && showsPlaceholderText {
                VStack(spacing: Spacing.xxSmall) {
                    Text(composer.completeName)
                        .textStyle(.byline)
                        .foregroundStyle(Palette.blue)
                        .multilineTextAlignment(.center)
                    if let years = composer.years {
                        Text(years).textStyle(.meta).foregroundStyle(Palette.secondary)
                    }
                }
                .padding(Spacing.small)
            }
        }
    }

    private func load() async {
        guard let url = composer.portraitURL.flatMap(URL.init(string:)) else {
            isMissing = true
            return
        }
        if let data = await PortraitCache.shared.data(for: url), let loaded = UIImage(data: data) {
            image = loaded
        } else {
            isMissing = true
        }
    }
}
