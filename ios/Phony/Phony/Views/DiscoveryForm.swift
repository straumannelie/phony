import SwiftUI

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
