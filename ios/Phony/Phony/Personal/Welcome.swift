import Foundation

nonisolated struct Welcome: Equatable, Sendable {
    enum Page: Equatable, Sendable {
        case name
        case composers
    }

    private(set) var page = Page.name
    var givenName = ""
    var composers: [Composer] = []
    private(set) var storedComposers: [Composer] = []
    private(set) var keptName: String?

    var canContinue: Bool {
        switch page {
        case .name: givenName.contains { !$0.isWhitespace }
        case .composers: !composers.isEmpty || !storedComposers.isEmpty
        }
    }

    mutating func leaveNamePage(keepingName: Bool) {
        keptName = keepingName ? givenName : nil
        page = .composers
    }

    mutating func receive(storedComposers stored: [Composer]) {
        guard stored != storedComposers else { return }
        storedComposers = stored
        composers = stored
    }

    static func yielding(_ moment: Date) -> Date {
        moment.addingTimeInterval(-100 * 365 * 86_400)
    }
}
