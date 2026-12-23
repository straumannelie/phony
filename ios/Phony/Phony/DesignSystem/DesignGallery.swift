#if DEBUG
    import SwiftUI

    enum DesignGallery: String, CaseIterable {
        case masthead
        case typography
        case sectionHeaders
        case marks
        case workRows
        case scoreColours

        @ViewBuilder
        var view: some View {
            switch self {
            case .masthead:
                VStack(spacing: 24) {
                    Masthead()
                    Masthead(isCompact: true)
                }
                .padding(.bottom, 24)
            case .typography:
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(TextStyle.allCases, id: \.self) { style in
                        Text(Self.sample(for: style))
                            .textStyle(style)
                            .foregroundStyle(Palette.ink)
                    }
                }
                .padding(23)
                .frame(maxWidth: .infinity, alignment: .leading)
            case .sectionHeaders:
                VStack(alignment: .leading, spacing: 32) {
                    SectionHeader(title: "Recent Discoveries", rule: .below) {
                        Image(systemName: "chevron.right")
                    }
                    SectionHeader("Activity")
                }
                .padding(23)
                .frame(maxWidth: .infinity, alignment: .leading)
            case .marks:
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 24) {
                        DiscoveredDot()
                        FavoriteStar()
                        ToListenMark()
                        MovementNumeral(numeral: "I", isFavourite: true)
                        MovementNumeral(numeral: "II", isFavourite: false)
                    }
                    HStack(spacing: 20) {
                        ForEach(Rating.allCases) { RatingMark(rating: $0) }
                    }
                    Soundholes {
                        Text("Statistics").textStyle(.sectionTitle).foregroundStyle(Palette.blue)
                    }
                }
                .padding(23)
                .frame(maxWidth: .infinity, alignment: .leading)
            case .workRows:
                VStack(spacing: 0) {
                    WorkRow(
                        title: "La Mer", detail: "Claude Debussy", detailStyle: .ui,
                        margin: LocalDay(iso: "2026-12-21"))
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).padding(.leading, 62)
                    WorkRow(
                        title: "Cello Concerto", detail: "Edward Elgar", detailStyle: .ui,
                        margin: LocalDay(iso: "2026-12-12"), trailing: .rating(.masterpiece))
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).padding(.leading, 62)
                    WorkRow(title: "Cello Sonata No. 1", detail: "F major, Op. 5 No. 1", margin: .some(nil))
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule)
                    WorkRow(
                        title: "Cello Concerto", overline: "Antonín Dvořák", detail: "B minor, Op. 104",
                        trailing: .discovered)
                }
                .padding(.horizontal, 23)
            case .scoreColours:
                HStack(spacing: 6) {
                    ForEach(Array(ScoreColour.papers.enumerated()), id: \.offset) { _, paper in
                        let ink = paper == ScoreColour.blue ? ScoreColour.inkOnBlue : ScoreColour.inkOnLight
                        Text("p")
                            .font(.custom("Lora-Italic", size: 28))
                            .foregroundStyle(Color(hex: ink))
                            .frame(width: 44, height: 64)
                            .background(Color(hex: paper))
                    }
                }
                .padding(23)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        static func sample(for style: TextStyle) -> String {
            switch style {
            case .libraryTitle: "LIBRARY"
            case .sectionTitle: "Composers"
            case .workTitle: "Cello Concerto"
            case .heading: "Recent Discoveries"
            case .workRow: "Cello Sonata No. 4"
            case .prose: "Adagio – Moderato"
            case .byline: "in E minor"
            case .smallCaps: "BEETHOVEN"
            case .ui: "Discovery date"
            case .meta: "C major, Op. 102 No. 1"
            case .month: "DEC"
            case .dateDay: "21"
            case .rating: "Enjoyed it"
            case .personalNumber: "148"
            case .statsNumber: "148"
            }
        }
    }

    #Preview("Design gallery") {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(DesignGallery.allCases, id: \.self) { $0.view }
            }
        }
        .background(Palette.paper)
    }
#endif
