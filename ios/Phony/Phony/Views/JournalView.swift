import SwiftData
import SwiftUI

struct JournalView: View {
    let services: AppServices
    let adding: AddPresenter
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @State private var summaries: [String: WorkSummary] = [:]
    @State private var chosenMonth: JournalMonth?
    @State private var isChoosingMonth = false
    @State private var scroll = ScrollPosition(edge: .top)

    var body: some View {
        let journal = Journal(records.map(\.values), timeZone: .current)
        let month = chosenMonth ?? journal.openingMonth(today: services.today)
        let days = journal.days(in: month)
        ScrollView {
            VStack(spacing: 0) {
                LibraryPageTitle(title: "Journal", ornament: .underline)
                RuledLine {
                    Button {
                        isChoosingMonth = true
                    } label: {
                        HStack(spacing: Spacing.small) {
                            Text(JournalLabel.month(month))
                                .font(.custom("Lora-Italic", size: 21, relativeTo: .title3))
                                .tracking(-0.5)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                            Image(systemName: "chevron.down").font(.system(size: 14, weight: .medium))
                        }
                        .foregroundStyle(Palette.blue)
                        .padding(.horizontal, Spacing.small)
                        .frame(minHeight: Layout.minimumHit)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Month, \(JournalLabel.month(month))")
                    .accessibilityHint("Chooses another month or year")
                    .accessibilityIdentifier("journal-month")
                }
                .padding(.top, Spacing.medium)
                if days.isEmpty {
                    EmptyPage(
                        title: journal.days.isEmpty ? "No dated discovery yet" : "Nothing this month",
                        message: "The discoveries you give a date to are kept here, day by day."
                    ) {
                        UnderlinedAction(title: "Add a discovery") { adding.present(.search) }
                            .accessibilityIdentifier("journal-add")
                    }
                    .padding(.top, Spacing.xHuge * 2)
                }
                ForEach(days) { day in
                    JournalDayRow(day: day, summaries: summaries)
                    Rectangle().fill(Palette.blue.opacity(0.35)).frame(height: Layout.rule).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .scrollPosition($scroll)
        .background(Palette.paper)
        .libraryPage("Journal")
        .onAppear {
            if chosenMonth == nil && !journal.days.isEmpty {
                chosenMonth = month
            }
        }
        .task(id: Set(journal.days.flatMap(\.entries).map(\.workID))) {
            let ids = Set(journal.days.flatMap(\.entries).map(\.workID))
            summaries = services.read([:]) { try $0.summaries(ids: ids) }
        }
        .sheet(isPresented: $isChoosingMonth) {
            JournalMonthSheet(
                selected: month, months: journal.months, years: journal.years(today: services.today)
            ) { chosen in
                chosenMonth = chosen
                scroll.scrollTo(edge: .top)
                isChoosingMonth = false
            }
        }
    }
}

struct JournalDayRow: View {
    let day: JournalDay
    let summaries: [String: WorkSummary]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            NavigationLink(value: Route.journalDay(day.day)) {
                VStack(spacing: 2) {
                    Text(JournalLabel.dayNumber(day.day)).textStyle(.dateDay)
                    Text(JournalLabel.shortWeekday(day.day)).textStyle(.month)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .foregroundStyle(Palette.blue)
                .frame(width: Layout.dateMarginWidth)
                .frame(minHeight: Layout.minimumHit)
                .padding(.vertical, Spacing.medium)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(JournalLabel.day(day.day))
            .accessibilityHint("Opens the program of the day")
            .accessibilityIdentifier("journal-day-\(day.day.iso)")
            Rectangle().fill(Palette.rule).frame(width: Layout.rule)
                .padding(.vertical, Spacing.medium)
                .padding(.leading, 7)
                .padding(.trailing, 14)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(day.entries.enumerated()), id: \.element.workID) { index, values in
                    if index > 0 {
                        Rectangle().fill(Palette.rule).frame(height: Layout.rule).accessibilityHidden(true)
                    }
                    if let work = summaries[values.workID] {
                        entry(values, work: work)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func entry(_ values: WorkRecordValues, work: WorkSummary) -> some View {
        NavigationLink(value: Route.work(work.id)) {
            VStack(alignment: .leading, spacing: 0) {
                WorkRow(
                    title: work.displayTitle.main,
                    overline: work.composerFullName,
                    detail: [work.displayTitle.detail, values.heardLive ? "In concert" : nil]
                        .compactMap(\.self).joined(separator: " · ").nilIfEmpty,
                    trailing: values.rating == .masterpiece ? .rating(.masterpiece) : .none
                )
                if let note = values.note {
                    QuotedNote(note: note, quoteOffset: 34)
                        .padding(.top, -Spacing.xxSmall)
                        .padding(.bottom, Spacing.medium)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("journal-work-\(work.id)")
    }
}

struct QuotedNote: View {
    let note: String
    let quoteOffset: CGFloat

    var body: some View {
        Text(note)
            .textStyle(.prose)
            .lineSpacing(3)
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .overlay(alignment: .topLeading) {
                Text("“")
                    .font(.custom("Lora-Italic", size: 34, relativeTo: .title))
                    .foregroundStyle(Palette.sanguine)
                    .fixedSize()
                    .offset(x: -quoteOffset, y: -7)
                    .accessibilityHidden(true)
            }
    }
}

struct JournalMonthSheet: View {
    @Environment(\.dismiss) private var dismiss
    let selected: JournalMonth
    let months: Set<JournalMonth>
    let years: ClosedRange<Int>
    let choose: (JournalMonth) -> Void
    @State private var year: Int

    init(
        selected: JournalMonth, months: Set<JournalMonth>, years: ClosedRange<Int>,
        choose: @escaping (JournalMonth) -> Void
    ) {
        self.selected = selected
        self.months = months
        self.years = min(years.lowerBound, selected.year)...max(years.upperBound, selected.year)
        self.choose = choose
        _year = State(initialValue: selected.year)
    }

    var body: some View {
        VStack(spacing: Spacing.medium) {
            HStack {
                arrow("chevron.left", label: "Previous year", target: year - 1)
                Spacer()
                Text(String(year))
                    .font(.custom("Lora-Regular", size: 27, relativeTo: .title2))
                    .foregroundStyle(Palette.blue)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("journal-year")
                Spacer()
                arrow("chevron.right", label: "Next year", target: year + 1)
            }
            Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.small), count: 3), spacing: 6) {
                ForEach(1...12, id: \.self) { month in
                    button(JournalMonth(year: year, month: month))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.xLarge)
        .padding(.top, Spacing.xxLarge)
        .presentationDetents([.height(370)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.paper)
    }

    private func arrow(_ symbol: String, label: String, target: Int) -> some View {
        Button {
            year = target
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Palette.blue)
                .frame(minWidth: Layout.minimumHit, minHeight: Layout.minimumHit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(years.contains(target) ? 1 : 0)
        .disabled(!years.contains(target))
        .accessibilityHidden(!years.contains(target))
        .accessibilityLabel(label)
    }

    private func button(_ month: JournalMonth) -> some View {
        let isSelected = month == selected
        let hasEntries = months.contains(month)
        return Button {
            choose(month)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.xxSmall) {
                Text(JournalLabel.shortMonthName(month.month))
                    .font(.custom("Lora-Regular", size: 19, relativeTo: .body))
                if hasEntries {
                    DiscoveredDot().frame(width: 5, height: 5).scaleEffect(0.65).accessibilityHidden(true)
                }
            }
            .foregroundStyle(isSelected ? Palette.paper : hasEntries ? Palette.blue : Palette.secondary)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isSelected ? Palette.blue : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(JournalLabel.month(month))
        .accessibilityValue(hasEntries ? "Has discoveries" : "Empty")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

struct JournalDayView: View {
    let services: AppServices
    let day: LocalDay
    @Environment(\.pageMargin) private var margin
    @Query private var records: [WorkRecord]
    @State private var summaries: [String: WorkSummary] = [:]

    var body: some View {
        let programme = Journal(records.map(\.values), timeZone: .current).day(day)
        let entries = programme?.entries ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LibraryPageTitle(title: "Journal", ornament: .underline)
                RuledLine {
                    WordFittingText(
                        text: JournalLabel.day(day), fontName: "Lora-Italic", sizes: [21], tracking: -0.025,
                        relativeTo: .title3, alignment: .center
                    )
                    .foregroundStyle(Palette.blue)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("journal-day-title")
                }
                .padding(.top, Spacing.medium)
                .padding(.bottom, Spacing.small)
                if let programme, !programme.concertEntries.isEmpty {
                    ConcertBanner(composers: composers(programme.concertEntries))
                        .padding(.bottom, Spacing.medium)
                }
                ForEach(Array(entries.enumerated()), id: \.element.workID) { index, values in
                    if index > 0 {
                        Rectangle().fill(Palette.blue).frame(height: Layout.rule).accessibilityHidden(true)
                    }
                    if let work = summaries[values.workID] {
                        ProgrammeEntry(
                            values: values, work: work, numeral: MovementTitle.roman(index + 1) ?? "",
                            marksConcert: programme?.isWhollyInConcert == false
                        )
                        .padding(.vertical, Spacing.large)
                    }
                }
            }
            .padding(.horizontal, margin)
            .padding(.bottom, Spacing.xHuge)
        }
        .background(Palette.paper)
        .libraryPage(JournalLabel.monthName(JournalMonth(day).month))
        .task(id: Set(entries.map(\.workID))) {
            let ids = Set(entries.map(\.workID))
            summaries = services.read([:]) { try $0.summaries(ids: ids) }
        }
    }

    private func composers(_ entries: [WorkRecordValues]) -> [String] {
        entries.compactMap { summaries[$0.workID]?.composerName }.reduce(into: []) { names, name in
            if !names.contains(name) {
                names.append(name)
            }
        }
    }
}

struct ConcertBanner: View {
    let composers: [String]

    var body: some View {
        VStack(spacing: Spacing.xxSmall) {
            Text("IN CONCERT")
                .font(.custom("Inter-Regular", size: 12.5, relativeTo: .caption))
                .tracking(2)
            Text(composers.joined(separator: "  ·  "))
                .font(.custom("CormorantGaramond-Regular", size: 26, relativeTo: .title2))
                .tracking(0.5)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Palette.paper)
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.small)
        .frame(maxWidth: .infinity)
        .background(Palette.blue)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("In concert: \(composers.joined(separator: ", "))")
        .accessibilityIdentifier("concert-banner")
    }
}

struct ProgrammeEntry: View {
    static let margin: CGFloat = 52

    let values: WorkRecordValues
    let work: WorkSummary
    let numeral: String
    let marksConcert: Bool

    var body: some View {
        let title = work.displayTitle
        let detail = [title.detail, marksConcert && values.heardLive ? "In concert" : nil]
            .compactMap(\.self).joined(separator: " · ").nilIfEmpty
        NavigationLink(value: Route.work(work.id)) {
            VStack(alignment: .leading, spacing: Spacing.large) {
                HStack(alignment: .top, spacing: 0) {
                    Text(numeral)
                        .font(.custom("CormorantGaramond-Regular", size: 27, relativeTo: .title2))
                        .foregroundStyle(Palette.blue)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(width: Self.margin - Spacing.xSmall)
                        .padding(.trailing, Spacing.xSmall)
                        .accessibilityHidden(true)
                    Rectangle().fill(Palette.rule).frame(width: Layout.rule).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Spacing.small) {
                                heading.fixedSize()
                                Spacer(minLength: 0)
                                mark
                            }
                            VStack(alignment: .leading, spacing: Spacing.xxSmall) {
                                heading
                                mark
                            }
                        }
                        WordFittingText(
                            text: title.main, fontName: "Lora-Regular", sizes: [31, 27, 23], tracking: -0.035,
                            relativeTo: .title
                        )
                        .foregroundStyle(Palette.ink)
                        if let detail {
                            Text(detail).font(.custom("Inter-Regular", size: 15, relativeTo: .subheadline))
                                .foregroundStyle(Palette.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, Spacing.xxSmall)
                    .padding(.leading, Spacing.medium)
                }
                .fixedSize(horizontal: false, vertical: true)
                if let note = values.note {
                    QuotedNote(note: note, quoteOffset: 34).padding(.leading, Self.margin + Spacing.medium)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("programme-\(work.id)")
    }

    private var heading: some View {
        ComposerIndexHeading(
            name: ComposerName(complete: work.composerFullName, short: work.composerName), showsRule: false)
    }

    @ViewBuilder
    private var mark: some View {
        if values.rating == .masterpiece {
            RatingMark(rating: .masterpiece).fixedSize()
        }
    }
}
