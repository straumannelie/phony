import Foundation

nonisolated enum RecentDiscoveries {
    static func ordered(_ records: [WorkRecordValues], timeZone: TimeZone) -> [WorkRecordValues] {
        let discovered = Dictionary(grouping: records, by: \.workID).values
            .compactMap { WorkRecordMerge.merge($0)?.kept }
            .filter(\.isDiscovered)
        return discovered.sorted { left, right in
            let leftDate = left.effectiveDiscoveredAt(in: timeZone) ?? .distantPast
            let rightDate = right.effectiveDiscoveredAt(in: timeZone) ?? .distantPast
            return leftDate == rightDate ? left.workID < right.workID : leftDate > rightDate
        }
    }
}
