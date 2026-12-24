import Foundation

nonisolated struct StatisticsWork: Equatable, Sendable {
    let summary: WorkSummary
    let form: String?
    let soloInstruments: [String]

    var isEssential: Bool { summary.isRecommended || summary.isPopular }

    var key: String? {
        guard let tonic = summary.keyTonic, let mode = summary.keyMode else { return nil }
        return "\(tonic) \(mode)"
    }
}

nonisolated struct StatisticsFacts: Equatable, Sendable {
    let works: [String: StatisticsWork]
    let composers: [String: Composer]
    let essentialCounts: [String: Int]
    let eras: [String]
}

nonisolated struct ActivityMonth: Equatable, Sendable, Identifiable {
    let month: JournalMonth
    let count: Int

    var id: JournalMonth { month }
}

nonisolated struct Activity: Equatable, Sendable {
    static let monthCount = 12

    let months: [ActivityMonth]
    let undated: Int

    init(_ discoveries: [WorkRecordValues], today: LocalDay) {
        let days = discoveries.compactMap(\.discoveryDay)
        let counts = Dictionary(grouping: days, by: JournalMonth.init).mapValues(\.count)
        let current = JournalMonth(today)
        months = (0..<Self.monthCount).map { index in
            let month = current.adding(months: index - Self.monthCount + 1)
            return ActivityMonth(month: month, count: counts[month] ?? 0)
        }
        undated = discoveries.count - days.count
    }
}

nonisolated struct ComposerStatistic: Equatable, Sendable, Identifiable {
    let composer: Composer
    let discovered: Int
    let discoveredEssentials: Int
    let essentials: Int

    var id: String { composer.id }

    var essentialShare: Double? {
        essentials > 0 ? Double(discoveredEssentials) / Double(essentials) : nil
    }
}

nonisolated struct ValueCount: Equatable, Sendable, Identifiable {
    let value: String
    let count: Int

    var id: String { value }
}

nonisolated struct RatingCount: Equatable, Sendable, Identifiable {
    let rating: Rating?
    let count: Int

    var id: Int { rating?.rawValue ?? 0 }
    var label: String { rating?.label ?? "Unrated" }
}

nonisolated struct CollectionStatistics: Equatable, Sendable {
    static let topComposerCount = 5
    static let soloInstrumentLimit = 5
    static let minimumSoloWorks = 3
    static let minimumSoloistCoverage = 0.5
    static let minimumKeyedWorks = 5
    static let minimumCommonKeyWorks = 3

    let total: Int
    let activity: Activity
    let topComposers: [ComposerStatistic]
    let eras: [ValueCount]
    let genres: [ValueCount]
    let ratings: [RatingCount]
    let inConcert: Int
    let soloInstruments: [ValueCount]
    let commonKey: ValueCount?

    init(_ records: [WorkRecordValues], facts: StatisticsFacts, today: LocalDay) {
        let discoveries = PersonalCollection.discoveries(records)
        let works = discoveries.compactMap { facts.works[$0.workID] }
        total = discoveries.count
        activity = Activity(discoveries, today: today)
        topComposers = Self.topComposers(works, facts: facts)
        let eraCounts = Self.counts(works.compactMap { facts.composers[$0.summary.composerID]?.epoch })
        eras = facts.eras.compactMap { era in eraCounts[era].map { ValueCount(value: era, count: $0) } }
        genres = Self.mostFrequentFirst(Self.counts(works.map(\.summary.genre)))
        ratings = (Rating.allCases.map(Optional.some) + [nil]).map { rating in
            RatingCount(rating: rating, count: discoveries.count { $0.rating == rating })
        }
        inConcert = discoveries.count(where: \.heardLive)
        soloInstruments = Self.soloInstruments(works)
        commonKey = Self.commonKey(
            discoveries.filter { $0.rating == .lovedIt || $0.rating == .masterpiece }
                .compactMap { facts.works[$0.workID] })
    }

    static func counts(_ values: [String]) -> [String: Int] {
        Dictionary(values.map { ($0, 1) }, uniquingKeysWith: +)
    }

    static func mostFrequentFirst(_ counts: [String: Int]) -> [ValueCount] {
        counts.map { ValueCount(value: $0.key, count: $0.value) }
            .sorted { $0.count == $1.count ? $0.value < $1.value : $0.count > $1.count }
    }

    static func topComposers(_ works: [StatisticsWork], facts: StatisticsFacts) -> [ComposerStatistic] {
        let statistics = Dictionary(grouping: works, by: \.summary.composerID).compactMap { id, works in
            facts.composers[id].map { composer in
                ComposerStatistic(
                    composer: composer, discovered: works.count,
                    discoveredEssentials: works.count(where: \.isEssential), essentials: facts.essentialCounts[id] ?? 0)
            }
        }
        let ordered = statistics.sorted { left, right in
            guard left.discovered == right.discovered else { return left.discovered > right.discovered }
            let order = left.composer.name.localizedStandardCompare(right.composer.name)
            return order == .orderedSame ? left.id < right.id : order == .orderedAscending
        }
        return Array(ordered.prefix(topComposerCount))
    }

    static func soloInstruments(_ works: [StatisticsWork]) -> [ValueCount] {
        let withSoloists = works.filter { !$0.soloInstruments.isEmpty }
        let concertos = works.filter { $0.form == CatalogueFilter.soloistForm }
        let known = concertos.count { !$0.soloInstruments.isEmpty }
        guard withSoloists.count >= minimumSoloWorks,
            Double(known) >= Double(concertos.count) * minimumSoloistCoverage
        else { return [] }
        return Array(mostFrequentFirst(counts(withSoloists.flatMap(\.soloInstruments))).prefix(soloInstrumentLimit))
    }

    static func commonKey(_ works: [StatisticsWork]) -> ValueCount? {
        let keys = works.compactMap(\.key)
        let ordered = mostFrequentFirst(counts(keys))
        guard keys.count >= minimumKeyedWorks, let first = ordered.first, first.count >= minimumCommonKeyWorks,
            ordered.dropFirst().first?.count != first.count
        else { return nil }
        return first
    }
}

nonisolated enum BarScale {
    static let minimumMaximum = 4

    static func maximum(_ counts: [Int]) -> Int {
        max(counts.max() ?? 0, minimumMaximum)
    }

    static func share(_ count: Int, of maximum: Int) -> Double {
        maximum > 0 ? Double(count) / Double(maximum) : 0
    }
}

nonisolated enum StatisticsLabel {
    static func works(_ count: Int) -> String {
        count == 1 ? "1 work" : "\(count) works"
    }

    static func composersTitle(_ count: Int) -> String {
        count == CollectionStatistics.topComposerCount ? "Top 5 Composers" : "Composers"
    }

    static func period(_ activity: Activity) -> String {
        guard let first = activity.months.first?.month, let last = activity.months.last?.month else { return "" }
        let start = JournalLabel.shortMonthName(first.month)
        let end = "\(JournalLabel.shortMonthName(last.month)) \(last.year)"
        return first.year == last.year ? "\(start) – \(end)" : "\(start) \(first.year) – \(end)"
    }

    static func spoken(_ activity: Activity) -> String {
        let months = activity.months.map { "\(JournalLabel.month($0.month)), \(works($0.count))" }
        let undated = activity.undated > 0 ? ["\(activity.undated) undated"] : []
        return (months + undated).joined(separator: "; ")
    }

    static func essentials(_ statistic: ComposerStatistic) -> String? {
        statistic.essentials > 0
            ? "\(statistic.discoveredEssentials) / \(statistic.essentials) \(statistic.essentials == 1 ? "essential" : "essentials")"
            : nil
    }

    static func spoken(_ statistic: ComposerStatistic) -> String {
        let essentials =
            statistic.essentials > 0
            ? "\(statistic.discoveredEssentials) of \(statistic.essentials) essential works discovered" : nil
        return [statistic.composer.completeName, works(statistic.discovered), essentials]
            .compactMap(\.self).joined(separator: ", ")
    }
}
