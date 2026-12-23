import SwiftUI

enum Palette {
    static let paper = Color(hex: 0xF4F0E7)
    static let blue = Color(hex: 0x274653)
    static let ink = Color(hex: 0x292822)
    static let secondary = Color(hex: 0x645F56)
    static let sanguine = Color(hex: 0xA14F32)
    static let rule = Color(hex: 0xC8C3B9)
    static let control = Color(hex: 0xE7E3DA)
    static let progressTrack = Color(hex: 0xDEDCD2)
    static let coverInk = Color(hex: 0x203F4C)

    static func scorePaper(composerID: String) -> Color {
        Color(hex: ScoreColour.paper(composerID: composerID))
    }

    static func scoreInk(composerID: String) -> Color {
        Color(hex: ScoreColour.ink(composerID: composerID))
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
