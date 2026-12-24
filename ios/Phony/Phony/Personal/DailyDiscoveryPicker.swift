import Foundation

nonisolated struct DailyPick: Equatable, Sendable {
    let composerID: String
    let workID: String
}

nonisolated enum DailyDiscoveryPicker {
    static let daysPerOpenDraw = 5

    static func pick<Generator: RandomNumberGenerator>(
        composerIDs: [String],
        undiscoveredWorkIDs: (String) throws -> [String],
        essentialWorkIDs: (String) throws -> Set<String>,
        using generator: inout Generator
    ) rethrows -> DailyPick? {
        for composerID in composerIDs.shuffled(using: &generator) {
            let undiscovered = try undiscoveredWorkIDs(composerID)
            let isOpenDraw = Int.random(in: 0..<daysPerOpenDraw, using: &generator) == 0
            let essential = isOpenDraw ? [] : undiscovered.filter(try essentialWorkIDs(composerID).contains)
            if let workID = (essential.isEmpty ? undiscovered : essential).randomElement(using: &generator) {
                return DailyPick(composerID: composerID, workID: workID)
            }
        }
        return nil
    }
}
