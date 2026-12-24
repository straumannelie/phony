import Foundation

nonisolated struct JournalMonth: Hashable, Comparable, Sendable {
    let year: Int
    let month: Int

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(_ day: LocalDay) {
        let parts = day.iso.split(separator: "-").compactMap { Int($0) }
        self.init(year: parts[0], month: parts[1])
    }

    func adding(months: Int) -> JournalMonth {
        let index = year * 12 + month - 1 + months
        return JournalMonth(year: index / 12, month: index % 12 + 1)
    }

    static func < (left: JournalMonth, right: JournalMonth) -> Bool {
        (left.year, left.month) < (right.year, right.month)
    }
}

nonisolated struct JournalDay: Equatable, Sendable, Identifiable {
    let day: LocalDay
    let entries: [WorkRecordValues]

    var id: LocalDay { day }

    var concertEntries: [WorkRecordValues] { entries.filter(\.heardLive) }
    var isWhollyInConcert: Bool { entries.allSatisfy(\.heardLive) }
}

nonisolated struct Journal: Equatable, Sendable {
    let days: [JournalDay]

    init(_ records: [WorkRecordValues], timeZone: TimeZone) {
        let dated = PersonalCollection.discoveries(records).filter { $0.discoveryDay != nil }
        days = Dictionary(grouping: dated, by: \.discoveryDay)
            .compactMap { day, entries in
                day.map { day in
                    JournalDay(
                        day: day,
                        entries: PersonalCollection.newestFirst(entries) { $0.effectiveDiscoveredAt(in: timeZone) }
                            .reversed()
                    )
                }
            }
            .sorted { $0.day > $1.day }
    }

    var months: Set<JournalMonth> { Set(days.map { JournalMonth($0.day) }) }

    func days(in month: JournalMonth) -> [JournalDay] {
        days.filter { JournalMonth($0.day) == month }
    }

    func day(_ day: LocalDay) -> JournalDay? {
        days.first { $0.day == day }
    }

    func openingMonth(today: LocalDay) -> JournalMonth {
        let current = JournalMonth(today)
        let months = months
        return months.contains(current) ? current : months.max() ?? current
    }

    func years(today: LocalDay) -> ClosedRange<Int> {
        let years = months.map(\.year) + [JournalMonth(today).year]
        return (years.min() ?? 0)...(years.max() ?? 0)
    }
}

nonisolated enum JournalLabel {
    static let locale = Locale(identifier: "en_GB")

    static func month(_ month: JournalMonth) -> String {
        "\(monthName(month.month)) \(month.year)"
    }

    static func monthName(_ month: Int) -> String {
        calendar.standaloneMonthSymbols[month - 1]
    }

    static func shortMonthName(_ month: Int) -> String {
        String(monthName(month).prefix(3))
    }

    static func shortWeekday(_ day: LocalDay) -> String {
        String(weekdayName(day).prefix(3)).uppercased()
    }

    static func dayNumber(_ day: LocalDay) -> String {
        String(day.iso.suffix(2))
    }

    static func day(_ day: LocalDay) -> String {
        "\(weekdayName(day)), \(Int(day.iso.suffix(2)) ?? 0) \(month(JournalMonth(day)))"
    }

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = .gmt
        return calendar
    }

    private static func weekdayName(_ day: LocalDay) -> String {
        guard let date = day.date(in: .gmt) else { return "" }
        return calendar.standaloneWeekdaySymbols[calendar.component(.weekday, from: date) - 1]
    }
}
