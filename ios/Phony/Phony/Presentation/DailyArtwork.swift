import Foundation

nonisolated enum DailyArtwork {
    static func index(on day: LocalDay, count: Int) -> Int? {
        guard count > 0, let dayNumber = dayNumber(day) else { return nil }
        guard count > 2 else { return dayNumber % count }
        let cycle = dayNumber / count
        var order = permutation(cycle: cycle, count: count)
        if order[0] == permutation(cycle: cycle - 1, count: count)[count - 1] {
            order.swapAt(0, 1)
        }
        return order[dayNumber % count]
    }

    static func dayNumber(_ day: LocalDay) -> Int? {
        day.date(in: .gmt).map { Int(($0.timeIntervalSince1970 / 86_400).rounded(.down)) }
    }

    static func permutation(cycle: Int, count: Int) -> [Int] {
        var generator = SplitMix64(seed: UInt64(bitPattern: Int64(cycle)) &+ UInt64(count) &* 0x9E37_79B9)
        var order = Array(0..<count)
        for index in stride(from: count - 1, to: 0, by: -1) {
            let other = Int(generator.next() % UInt64(index + 1))
            order.swapAt(index, other)
        }
        return order
    }
}

nonisolated struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}
