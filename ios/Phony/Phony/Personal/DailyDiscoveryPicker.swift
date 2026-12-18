import Foundation

nonisolated struct DailyPick: Equatable, Sendable {
    let composerID: String
    let workID: String
}

nonisolated enum DailyDiscoveryPicker {
    static func pick<Generator: RandomNumberGenerator>(
        composerIDs: [String],
        undiscoveredWorkIDs: (String) throws -> [String],
        using generator: inout Generator
    ) rethrows -> DailyPick? {
        for composerID in composerIDs.shuffled(using: &generator) {
            if let workID = try undiscoveredWorkIDs(composerID).randomElement(using: &generator) {
                return DailyPick(composerID: composerID, workID: workID)
            }
        }
        return nil
    }
}
