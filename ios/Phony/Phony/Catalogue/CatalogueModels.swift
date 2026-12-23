import Foundation

nonisolated struct Biography: Hashable, Sendable {
    let text: String
    let sourceURL: String?
    let revisionURL: String?
    let attribution: String?
    let license: String?
    let licenseURL: String?
}

nonisolated struct Composer: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let completeName: String
    let birthYear: Int?
    let deathYear: Int?
    let epoch: String?
    let nationality: String?
    let portraitURL: String?
    let isPriority: Bool
    let workCount: Int
    let biography: Biography?

    var years: String? {
        switch (birthYear, deathYear) {
        case (let birth?, let death?): "\(birth)–\(death)"
        case (let birth?, nil): "\(birth)–"
        case (nil, let death?): "–\(death)"
        case (nil, nil): nil
        }
    }
}

nonisolated struct WorkSummary: Identifiable, Hashable, Sendable {
    let id: String
    let composerID: String
    let composerName: String
    let title: String
    let subtitle: String?
    let genre: String
    let isPopular: Bool
    let isRecommended: Bool
    let keyTonic: String?
    let keyMode: String?
    let references: [String]
    let composerFullName: String

    var displayTitle: WorkTitle {
        WorkTitle(title: title, keyTonic: keyTonic, keyMode: keyMode, references: references)
    }
}

nonisolated struct Movement: Identifiable, Hashable, Sendable {
    let order: Int
    let title: String
    let kind: String?
    let musicbrainzID: String

    var id: String { musicbrainzID }
}

nonisolated struct Work: Identifiable, Hashable, Sendable {
    let summary: WorkSummary
    let redirectTo: String?
    let form: String?
    let compositionBegin: String?
    let compositionEnd: String?
    let musicbrainzID: String?
    let instruments: [String]
    let soloInstruments: [String]
    let catalogueReferences: [String]
    let movements: [Movement]

    var id: String { summary.id }

    var keyTonic: String? { summary.keyTonic }
    var keyMode: String? { summary.keyMode }

    var key: String? {
        guard let keyTonic else { return nil }
        return keyMode.map { "\(keyTonic) \($0)" } ?? keyTonic
    }

    var composition: String? {
        switch (compositionBegin, compositionEnd) {
        case (let begin?, let end?): begin == end ? begin : "\(begin) – \(end)"
        case (let begin?, nil): begin
        case (nil, let end?): end
        case (nil, nil): nil
        }
    }
}
