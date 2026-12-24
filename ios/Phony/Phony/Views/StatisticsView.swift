import SwiftData
import SwiftUI

struct StatisticsView: View {
    let services: AppServices
    let adding: AddPresenter
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @State private var facts: StatisticsFacts?

    var body: some View {
        let values = records.map(\.values)
        let discoveries = PersonalCollection.discoveries(values)
        ScrollView {
            VStack(spacing: Spacing.xLarge) {
                LibraryPageTitle(title: "Statistics", ornament: .soundholes)
                StatisticsTotal(count: discoveries.count)
                if discoveries.isEmpty {
                    empty
                } else if let facts {
                    StatisticsSections(
                        statistics: CollectionStatistics(values, facts: facts, today: services.today))
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .libraryPage("Statistics")
        .task(id: Set(discoveries.map(\.workID))) {
            let ids = Set(discoveries.map(\.workID))
            facts = services.read(nil) { try $0.statisticsFacts(ids: ids) }
        }
    }

    private var empty: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
            EmptyPage(title: "No discoveries yet", message: "Add a work to start your collection.") {
                UnderlinedAction(title: "Add a discovery") { adding.present(.search) }
                    .accessibilityIdentifier("statistics-add")
            }
            .padding(.top, Spacing.xHuge * 2)
        }
    }
}

struct StatisticsTotal: View {
    let count: Int

    var body: some View {
        VStack(spacing: Spacing.xxSmall) {
            RuledLine {
                Text(verbatim: "\(count)")
                    .textStyle(.statsNumber)
                    .foregroundStyle(Palette.blue)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, Spacing.small)
            }
            HStack(spacing: Spacing.small) {
                Text(count == 1 ? "work discovered" : "works discovered")
                    .font(.custom("Lora-Italic", size: 22, relativeTo: .title3))
                    .tracking(-0.5)
                    .foregroundStyle(Palette.blue)
                DiscoveredDot()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(StatisticsLabel.works(count)) discovered")
        .accessibilityIdentifier("statistics-total")
    }
}

struct StatisticsSections: View {
    let statistics: CollectionStatistics

    var body: some View {
        ActivitySection(activity: statistics.activity)
        if !statistics.topComposers.isEmpty {
            TopComposersSection(composers: statistics.topComposers)
        }
        if !statistics.eras.isEmpty {
            BarSection(title: "Musical eras", values: statistics.eras)
        }
        if !statistics.genres.isEmpty {
            BarSection(title: "Genres", values: statistics.genres)
        }
        RatingsSection(ratings: statistics.ratings)
        if statistics.inConcert > 0 {
            SectionHeader(title: "In concert") {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xSmall) {
                    PersonalNumber(value: statistics.inConcert)
                    Text(statistics.inConcert == 1 ? "work" : "works").textStyle(.byline)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("statistics-in-concert")
        }
        if !statistics.soloInstruments.isEmpty {
            SoloInstrumentsSection(instruments: statistics.soloInstruments)
        }
        if let key = statistics.commonKey {
            CommonKeySection(key: key)
        }
    }
}

struct ActivitySection: View {
    static let chartHeight: CGFloat = 106

    let activity: Activity
    @Environment(\.dynamicTypeSize) private var typeSize

    private var maximum: Int { BarScale.maximum(activity.months.map(\.count)) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.large) {
                    heading
                    period
                    Spacer(minLength: 0)
                    undated
                }
                .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                    heading
                    period
                    undated
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Group {
                if typeSize > .xLarge {
                    list
                } else {
                    chart
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Works discovered each month")
            .accessibilityValue(StatisticsLabel.spoken(activity))
            .accessibilityIdentifier("statistics-activity")
        }
    }

    private var heading: some View {
        Text("Activity").textStyle(.heading).foregroundStyle(Palette.blue).fixedSize()
            .accessibilityAddTraits(.isHeader)
    }

    private var period: some View {
        Text(StatisticsLabel.period(activity))
            .font(.custom("Lora-Italic", size: 16, relativeTo: .body))
            .tracking(-0.4)
            .foregroundStyle(Palette.secondary)
            .fixedSize()
            .accessibilityIdentifier("statistics-period")
    }

    @ViewBuilder
    private var undated: some View {
        if activity.undated > 0 {
            Text("\(activity.undated) undated").textStyle(.meta).foregroundStyle(Palette.secondary).fixedSize()
                .accessibilityIdentifier("statistics-undated")
        }
    }

    private var chart: some View {
        VStack(spacing: Spacing.xSmall) {
            columns { month in
                VStack(spacing: Spacing.xxSmall) {
                    Text(verbatim: "\(month.count)")
                        .font(.custom("Inter-Regular", size: 13.5, relativeTo: .caption))
                        .foregroundStyle(Palette.blue)
                        .fixedSize()
                    Rectangle().fill(Palette.blue)
                        .frame(height: Self.chartHeight * BarScale.share(month.count, of: maximum))
                        .padding(.horizontal, 6)
                }
            }
            .frame(minHeight: Self.chartHeight + Spacing.large, alignment: .bottom)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Palette.blue).frame(height: Layout.rule)
            }
            columns { month in
                Text(JournalLabel.shortMonthName(month.month.month))
                    .font(.custom("Inter-Regular", size: 12, relativeTo: .caption))
                    .tracking(-0.3)
                    .foregroundStyle(Palette.blue)
                    .fixedSize()
                    .overlay(alignment: .bottom) {
                        if month == activity.months.last {
                            currentMonthMark
                        }
                    }
            }
        }
        .padding(.bottom, Spacing.xSmall)
    }

    private func columns(@ViewBuilder _ column: @escaping (ActivityMonth) -> some View) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(activity.months) { month in
                column(month).frame(minWidth: 0, maxWidth: .infinity)
            }
        }
    }

    private var currentMonthMark: some View {
        Image(.markUnderline)
            .renderingMode(.template)
            .resizable()
            .frame(height: 5)
            .padding(.horizontal, -2)
            .foregroundStyle(Palette.sanguine)
            .offset(y: 6)
    }

    private var list: some View {
        VStack(spacing: Spacing.xSmall) {
            ForEach(activity.months) { month in
                BarRow(count: month.count, maximum: maximum) {
                    Text(JournalLabel.month(month.month)).textStyle(.prose).foregroundStyle(Palette.ink)
                }
            }
        }
    }
}

struct WorksHeader: View {
    let title: String

    var body: some View {
        SectionHeader(title: title) {
            Text("Works").textStyle(.meta).foregroundStyle(Palette.secondary).accessibilityHidden(true)
        }
    }
}

struct TopComposersSection: View {
    let composers: [ComposerStatistic]

    var body: some View {
        VStack(spacing: 0) {
            WorksHeader(title: StatisticsLabel.composersTitle(composers.count))
            ForEach(composers) { statistic in
                if statistic.id != composers.first?.id {
                    Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                }
                NavigationLink(value: Route.composer(statistic.id)) {
                    ComposerStatisticRow(statistic: statistic)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(StatisticsLabel.spoken(statistic))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("statistics-composer-\(statistic.id)")
            }
        }
    }
}

struct ComposerStatisticRow: View {
    let statistic: ComposerStatistic
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: Spacing.small) {
            Portrait(composer: statistic.composer, showsPlaceholderText: false).frame(width: 45, height: 54)
            VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                name.fixedSize(horizontal: false, vertical: true)
                if let essentials = StatisticsLabel.essentials(statistic), let share = statistic.essentialShare {
                    let layout =
                        typeSize > .xLarge
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xSmall))
                        : AnyLayout(HStackLayout(spacing: Spacing.small))
                    layout {
                        Text(essentials).textStyle(.meta).foregroundStyle(Palette.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: typeSize > .xLarge ? nil : 116, alignment: .leading)
                        ProgressTrack(share: share)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PersonalNumber(value: statistic.discovered).fixedSize().frame(minWidth: 44, alignment: .trailing)
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private var name: Text {
        let name = ComposerName(statistic.composer)
        let family = Text(name.family).font(TextStyle.workRow.font).tracking(TextStyle.workRow.tracking)
            .foregroundStyle(Palette.ink)
        guard let given = name.given else { return family }
        let first = Text("\(given)  ").font(TextStyle.byline.font).tracking(TextStyle.byline.tracking)
            .foregroundStyle(Palette.blue)
        return Text("\(first)\(family)")
    }
}

struct ProgressTrack: View {
    let share: Double

    var body: some View {
        FilledBar(share: share).frame(height: 4).background(Palette.progressTrack)
            .frame(maxWidth: 124).accessibilityHidden(true)
    }
}

struct FilledBar: View {
    let share: Double

    var body: some View {
        GeometryReader { proxy in
            Rectangle().fill(Palette.blue).frame(width: proxy.size.width * min(max(share, 0), 1))
        }
    }
}

struct BarRow<Label: View>: View {
    static var barHeight: CGFloat { 8.5 }

    let count: Int
    let maximum: Int
    @ViewBuilder let label: () -> Label
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var labelWidth = 124

    var body: some View {
        if typeSize > .xLarge {
            VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.small) {
                    label().fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    number
                }
                if count > 0 {
                    bar
                }
            }
            .padding(.vertical, Spacing.xxSmall)
        } else {
            HStack(spacing: Spacing.small) {
                label().fixedSize().frame(width: labelWidth, alignment: .leading)
                bar
                number
            }
        }
    }

    private var bar: some View {
        FilledBar(share: BarScale.share(count, of: maximum)).frame(height: Self.barHeight)
    }

    private var number: some View {
        Text(verbatim: "\(count)").textStyle(.ui).foregroundStyle(Palette.blue).fixedSize()
            .frame(minWidth: 32, alignment: .trailing)
    }
}

struct BarSection: View {
    let title: String
    let values: [ValueCount]

    var body: some View {
        let maximum = BarScale.maximum(values.map(\.count))
        VStack(spacing: Spacing.medium) {
            WorksHeader(title: title)
            VStack(spacing: Spacing.small) {
                ForEach(values) { value in
                    BarRow(count: value.count, maximum: maximum) {
                        Text(value.value).textStyle(.prose).foregroundStyle(Palette.ink)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(value.value)
                    .accessibilityValue(StatisticsLabel.works(value.count))
                    .accessibilityIdentifier("bar-\(value.value)")
                }
            }
        }
    }
}

struct RatingsSection: View {
    let ratings: [RatingCount]

    var body: some View {
        let maximum = BarScale.maximum(ratings.map(\.count))
        VStack(spacing: Spacing.medium) {
            WorksHeader(title: "Ratings")
            VStack(spacing: Spacing.small) {
                ForEach(ratings) { rating in
                    BarRow(count: rating.count, maximum: maximum) {
                        if let mark = rating.rating {
                            RatingMark(rating: mark, ink: mark == .masterpiece ? Palette.sanguine : Palette.ink)
                                .padding(.leading, mark == .masterpiece ? 0 : 2)
                        } else {
                            Text(rating.label).textStyle(.ui).foregroundStyle(Palette.secondary)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(rating.label)
                    .accessibilityValue(StatisticsLabel.works(rating.count))
                    .accessibilityIdentifier("bar-\(rating.label)")
                }
            }
        }
    }
}

struct SoloInstrumentsSection: View {
    let instruments: [ValueCount]

    var body: some View {
        VStack(spacing: Spacing.small) {
            WorksHeader(title: "Solo instruments")
            ForEach(instruments) { instrument in
                HStack(spacing: Spacing.medium) {
                    Text(instrument.value).textStyle(.prose).foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                    DottedLeader().frame(minWidth: Spacing.large)
                    Text(verbatim: "\(instrument.count)").textStyle(.ui).foregroundStyle(Palette.blue).fixedSize()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(instrument.value)
                .accessibilityValue(StatisticsLabel.works(instrument.count))
                .accessibilityIdentifier("solo-\(instrument.value)")
            }
        }
    }
}

struct CommonKeySection: View {
    let key: ValueCount

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            SectionHeader(title: "Most common key") {
                Text(key.value).font(.custom("Lora-Italic", size: 22, relativeTo: .title3)).tracking(-0.5)
            }
            HStack(alignment: .firstTextBaseline) {
                Text("Loved it and Masterpiece").fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Spacing.small)
                Text(StatisticsLabel.works(key.count)).fixedSize()
            }
            .textStyle(.meta)
            .foregroundStyle(Palette.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("statistics-common-key")
    }
}
