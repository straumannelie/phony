import SwiftUI
import UIKit

struct ArtworkSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pageMargin) private var margin
    let artwork: Artwork
    let painting: UIImage?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    if let painting {
                        Image(uiImage: painting)
                            .resizable()
                            .scaledToFit()
                            .accessibilityLabel(artwork.altText)
                    }
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(artwork.title)
                            .textStyle(.heading)
                            .foregroundStyle(Palette.blue)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(artwork.artist).textStyle(.byline).foregroundStyle(Palette.ink)
                        Text([artwork.date, artwork.medium].joined(separator: ", "))
                            .textStyle(.ui)
                            .foregroundStyle(Palette.secondary)
                    }
                    .padding(.horizontal, margin)
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).padding(.horizontal, margin)
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(artwork.museum)
                        Text("\(artwork.credit) · \(artwork.accessionNumber)")
                        if let licence = URL(string: artwork.licenseURL) {
                            Link(artwork.license, destination: licence)
                        }
                    }
                    .textStyle(.meta)
                    .foregroundStyle(Palette.secondary)
                    .padding(.horizontal, margin)
                    if let source = URL(string: artwork.source) {
                        Link(destination: source) {
                            HStack(spacing: Spacing.xSmall) {
                                Text("View the museum record")
                                Image(systemName: "arrow.up.right").accessibilityHidden(true)
                            }
                            .textStyle(.ui)
                            .foregroundStyle(Palette.blue)
                            .frame(minHeight: Layout.minimumHit)
                        }
                        .padding(.horizontal, margin)
                    }
                }
                .padding(.bottom, Spacing.xHuge)
            }
            .background(Palette.paper)
            .navigationTitle("Painting")
            .navigationBarTitleDisplayMode(.inline)
            .opaqueNavigationBar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Close")
                }
            }
        }
        .tint(Palette.blue)
        .presentationBackground(Palette.paper)
    }
}
