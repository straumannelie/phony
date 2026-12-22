import SwiftUI

nonisolated struct DiscoveryDraft: Equatable, Sendable {
    var hasDate: Bool
    var date: Date
    var rating: Rating?
    var note: String
    var heardLive: Bool

    init(values: WorkRecordValues?, now: Date, timeZone: TimeZone) {
        let discovery = values.flatMap { $0.isDiscovered ? $0 : nil }
        hasDate = discovery.map { $0.discoveryDay != nil } ?? true
        date = discovery?.discoveryDay?.date(in: timeZone) ?? now
        rating = discovery?.rating
        note = discovery?.note ?? ""
        heardLive = discovery?.heardLive ?? false
    }

    func details(in timeZone: TimeZone) -> DiscoveryDetails {
        DiscoveryDetails(
            day: hasDate ? LocalDay(date: date, timeZone: timeZone) : nil, rating: rating, note: note,
            heardLive: heardLive
        )
    }
}

struct DiscoveryForm: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    private let work: WorkSummary
    @State private var draft: DiscoveryDraft

    init(work: WorkSummary, values: WorkRecordValues?) {
        self.work = work
        _draft = State(initialValue: DiscoveryDraft(values: values, now: .now, timeZone: .current))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    WorkLabel(work: work)
                }
                Section {
                    Toggle("Set a date", isOn: $draft.hasDate)
                    if draft.hasDate {
                        DatePicker("Date", selection: $draft.date, displayedComponents: .date)
                    }
                    Picker("Rating", selection: $draft.rating) {
                        Text("No rating").tag(Rating?.none)
                        ForEach(Rating.allCases) { rating in
                            Text(rating.label).tag(Rating?.some(rating))
                        }
                    }
                    Toggle("Heard live", isOn: $draft.heardLive)
                }
                Section("Note") {
                    TextEditor(text: $draft.note)
                        .frame(minHeight: 120)
                        .accessibilityIdentifier("discovery-note")
                }
            }
            .navigationTitle("Discovery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                        dismiss()
                    }
                }
            }
        }
    }

    private func save() {
        let details = draft.details(in: .current)
        services.write { try $0.saveDiscovery(workID: work.id, details: details) }
    }
}
