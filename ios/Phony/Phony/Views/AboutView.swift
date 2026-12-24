import SwiftData
import SwiftUI

struct AboutView: View {
    let services: AppServices
    @Environment(\.pageMargin) private var margin
    @Query private var profiles: [Profile]
    @State private var isEditingName = false

    var body: some View {
        let givenName = ProfileMerge.merge(profiles.map(\.values))?.givenName
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LibraryPageTitle(title: "About", ornament: .underline)
                    .padding(.bottom, Spacing.xxLarge)
                AboutRow(title: "Your name", value: givenName ?? "Add") { isEditingName = true }
                    .accessibilityIdentifier("about-name")
                AboutRule()
                DataExport(services: services)
                AboutRule()
                NavigationLink(value: Route.credits) {
                    AboutRowLabel(title: "Credits & Licenses", value: nil)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("about-credits")
                if let version = AppVersion.label {
                    Text(version)
                        .textStyle(.meta)
                        .foregroundStyle(Palette.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Spacing.huge)
                        .accessibilityIdentifier("about-version")
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .libraryPage("About")
        .sheet(isPresented: $isEditingName) {
            GivenNameSheet(givenName: givenName ?? "")
                .environment(services)
        }
    }
}

struct AboutRule: View {
    var body: some View {
        Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
    }
}

struct AboutRow: View {
    let title: String
    let value: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AboutRowLabel(title: title, value: value)
        }
        .buttonStyle(.plain)
    }
}

struct AboutRowLabel: View {
    let title: String
    let value: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
            Text(title).textStyle(.workRow).foregroundStyle(Palette.blue)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.small)
            if let value {
                Text(value).textStyle(.ui).foregroundStyle(Palette.secondary)
            }
            Image(systemName: "chevron.right").font(.system(size: 15)).foregroundStyle(Palette.blue)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 62)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

nonisolated extension CloudSyncStatus.Summary {
    func text(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        switch self {
        case .waiting:
            return "Waiting for the first confirmation from iCloud."
        case .sent(let date):
            var style = Date.FormatStyle(date: .long, time: .shortened)
            style.locale = locale
            style.timeZone = timeZone
            return "Last sent to your iCloud: \(date.formatted(style))."
        case .failed:
            return "The last exchange with iCloud did not succeed. "
                + "Your collection is still on this iPhone, and Phony will try again."
        case .noAccount:
            return "iCloud is not available, so your changes stay on this iPhone. "
                + "Check in Settings that you are signed in to iCloud."
        }
    }
}

struct DataExport: View {
    let services: AppServices
    @State private var file: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text("Your data").textStyle(.workRow).foregroundStyle(Palette.blue)
                .accessibilityAddTraits(.isHeader)
            Group {
                Text("Your collection is stored on this iPhone. You can keep a copy as a JSON file.")
                Text(services.cloudSync.status.summary.text())
                    .accessibilityIdentifier("about-icloud")
            }
            .textStyle(.meta)
            .lineSpacing(3)
            .foregroundStyle(Palette.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Group {
                if let file {
                    ShareLink(item: file) { label("Share \(file.lastPathComponent)", symbol: "square.and.arrow.up") }
                } else {
                    Button {
                        file = services.exportFile()
                    } label: {
                        label("Export my data", symbol: "doc.badge.arrow.up")
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("about-export")
        }
        .padding(.vertical, Spacing.large)
        .onDisappear { file = nil }
    }

    private func label(_ title: String, symbol: String) -> some View {
        HStack(spacing: Spacing.xSmall) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(title).multilineTextAlignment(.leading)
        }
        .textStyle(.ui)
        .foregroundStyle(Palette.blue)
        .frame(minHeight: Layout.minimumHit)
        .contentShape(Rectangle())
    }
}

struct CreditsView: View {
    @Environment(\.pageMargin) private var margin

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LibraryPageTitle(title: "Credits & Licenses", ornament: .underline, size: 34)
                    .padding(.bottom, Spacing.xxLarge)
                SectionHeader("Catalogue")
                ForEach(Credits.data) { credit in
                    CreditRow(credit: credit)
                    AboutRule()
                }
                SectionHeader("Paintings").padding(.top, Spacing.xxLarge)
                CreditRow(credit: Credits.paintings)
                SectionHeader("Fonts").padding(.top, Spacing.large)
                Text("Used under the SIL Open Font License 1.1. Tap a name to read its text.")
                    .textStyle(.meta)
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Spacing.small)
                ForEach(Credits.fonts) { font in
                    NavigationLink(value: Route.license(font.name)) {
                        VStack(alignment: .leading, spacing: 0) {
                            AboutRowLabel(title: font.name, value: nil)
                            Text(font.use)
                                .textStyle(.meta)
                                .foregroundStyle(Palette.secondary)
                                .multilineTextAlignment(.leading)
                                .padding(.top, -Spacing.small)
                                .padding(.bottom, Spacing.medium)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("font-\(font.name)")
                    AboutRule()
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .libraryPage("Credits & Licenses")
    }
}

struct CreditRow: View {
    let credit: Credit

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(credit.name).textStyle(.workRow).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text(credit.detail)
                .textStyle(.meta)
                .lineSpacing(3)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.large) { links }
                VStack(alignment: .leading, spacing: 0) { links }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Spacing.medium)
        .padding(.bottom, Spacing.xxSmall)
    }

    @ViewBuilder
    private var links: some View {
        if let source = credit.source {
            link(source.host()?.replacingOccurrences(of: "www.", with: "") ?? credit.name, to: source)
        }
        if let licenseURL = credit.licenseURL {
            link(credit.license, to: licenseURL)
        }
    }

    private func link(_ title: String, to url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: Spacing.xxSmall) {
                Text(title)
                Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .medium))
                    .accessibilityHidden(true)
            }
            .textStyle(.meta)
            .foregroundStyle(Palette.blue)
            .fixedSize()
            .frame(minHeight: Layout.minimumHit)
            .contentShape(Rectangle())
        }
    }
}

struct LicenseView: View {
    @Environment(\.pageMargin) private var margin
    let name: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) {
                LibraryPageTitle(title: name, ornament: .underline, size: 34)
                Text(Credits.licenseText(of: name) ?? "")
                    .textStyle(.meta)
                    .lineSpacing(3)
                    .foregroundStyle(Palette.ink)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("license-text")
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .libraryPage(name)
    }
}
