import SwiftUI

struct DiscoveryForm: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    private let work: WorkSummary
    @State private var hasDate: Bool
    @State private var date: Date
    @State private var rating: Rating?
    @State private var note: String
    @State private var heardLive: Bool

    init(work: WorkSummary, values: WorkRecordValues?) {
        let discovery = values.flatMap { $0.isDiscovered ? $0 : nil }
        self.work = work
        _hasDate = State(initialValue: discovery?.discoveryDay != nil)
        _date = State(initialValue: discovery?.discoveryDay?.date(in: .current) ?? .now)
        _rating = State(initialValue: discovery?.rating)
        _note = State(initialValue: discovery?.note ?? "")
        _heardLive = State(initialValue: discovery?.heardLive ?? false)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    WorkLabel(work: work)
                }
                Section {
                    Toggle("Set a date", isOn: $hasDate)
                    if hasDate {
                        DatePicker("Date", selection: $date, displayedComponents: .date)
                    }
                    Picker("Rating", selection: $rating) {
                        Text("No rating").tag(Rating?.none)
                        ForEach(Rating.allCases) { rating in
                            Text(rating.label).tag(Rating?.some(rating))
                        }
                    }
                    Toggle("Heard live", isOn: $heardLive)
                }
                Section("Note") {
                    TextEditor(text: $note)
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
        let details = DiscoveryDetails(
            day: hasDate ? LocalDay(date: date, timeZone: .current) : nil, rating: rating, note: note,
            heardLive: heardLive
        )
        services.write { try $0.saveDiscovery(workID: work.id, details: details) }
    }
}
