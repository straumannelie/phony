import SwiftUI

struct DateMargin: View {
    let day: LocalDay?
    var showsYear = false

    private var date: Date? { day?.date(in: .current) }

    var body: some View {
        VStack(spacing: 2) {
            if let date {
                Text(date, format: .dateTime.day(.twoDigits))
                    .textStyle(.dateDay)
                    .foregroundStyle(Palette.blue)
                Text(date.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .textStyle(.month)
                    .foregroundStyle(Palette.blue)
                if showsYear {
                    Text(date, format: .dateTime.year())
                        .textStyle(.month)
                        .foregroundStyle(Palette.blue)
                }
            }
        }
        .frame(width: Layout.dateMarginWidth)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.map { $0.formatted(date: .long, time: .omitted) } ?? "Undated")
    }
}

struct WorkRow: View {
    enum Trailing {
        case none
        case discovered
        case rating(Rating)
    }

    let title: String
    var overline: String?
    var detail: String?
    var detailStyle: TextStyle = .meta
    var margin: LocalDay??
    var trailing: Trailing = .none

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.medium) {
            if let margin {
                DateMargin(day: margin)
                    .padding(.top, 2)
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(Palette.rule).frame(width: Layout.rule).offset(x: Spacing.medium / 2)
                    }
            }
            VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                if let overline {
                    Text(overline).textStyle(.byline).foregroundStyle(Palette.blue)
                }
                Text(title).textStyle(.workRow).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail {
                    Text(detail).textStyle(detailStyle).foregroundStyle(Palette.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailingMark
        }
        .padding(.vertical, Spacing.small)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var trailingMark: some View {
        switch trailing {
        case .none: EmptyView()
        case .discovered: DiscoveredDot().frame(maxHeight: .infinity)
        case .rating(let rating): RatingMark(rating: rating).frame(maxHeight: .infinity)
        }
    }
}

#Preview("Work rows") {
    VStack(spacing: 0) {
        WorkRow(title: "La Mer", detail: "Claude Debussy", detailStyle: .ui, margin: LocalDay(iso: "2026-12-21"))
        Divider().overlay(Palette.rule)
        WorkRow(
            title: "Cello Concerto", detail: "Edward Elgar", detailStyle: .ui, margin: LocalDay(iso: "2026-12-12"),
            trailing: .rating(.masterpiece))
        Divider().overlay(Palette.rule)
        WorkRow(title: "Cello Sonata No. 1", detail: "F major, Op. 5 No. 1", margin: .some(nil))
        Divider().overlay(Palette.rule)
        WorkRow(title: "Cello Concerto", overline: "Antonín Dvořák", detail: "B minor, Op. 104", trailing: .discovered)
    }
    .padding(.horizontal, 23)
    .background(Palette.paper)
}
