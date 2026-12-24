import Foundation

nonisolated enum ScoreColour {
    static let blue: UInt32 = 0x274653
    static let ivory: UInt32 = 0xEAE5D9
    static let papers: [UInt32] = [blue, blue, 0xB6CAD3, 0xB6CAD3, 0xD5DFE0, 0xD5DFE0, ivory, 0xE5CB94]
    static let inkOnBlue: UInt32 = 0xF4F0E7
    static let inkOnLight: UInt32 = 0x203F4C

    static func digest(_ text: String) -> UInt32 {
        text.utf8.reduce(UInt32(0x811C_9DC5)) { hash, byte in (hash ^ UInt32(byte)) &* 0x0100_0193 }
    }

    static func slot(composerID: String) -> Int {
        Int(digest(composerID) % UInt32(papers.count))
    }

    static func paper(composerID: String) -> UInt32 {
        papers[slot(composerID: composerID)]
    }

    static func ink(composerID: String) -> UInt32 {
        paper(composerID: composerID) == blue ? inkOnBlue : inkOnLight
    }

    static func needsOutline(composerID: String) -> Bool {
        paper(composerID: composerID) == ivory
    }
}
