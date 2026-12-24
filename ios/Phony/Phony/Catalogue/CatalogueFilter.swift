import Foundation

nonisolated enum FilterFamily: String, CaseIterable, Hashable, Sendable, Identifiable {
    case form = "Form"
    case instrument = "Instrument"
    case era = "Era"
    case genre = "Genre"
    case composer = "Composer"

    var id: String { rawValue }
}

nonisolated struct FilterOption: Hashable, Sendable, Identifiable {
    let value: String
    let label: String
    let count: Int

    var id: String { value }
}

nonisolated struct CatalogueFilter: Hashable, Sendable {
    static let soloistForm = "Concerto"

    var query = ""
    private(set) var selections: [FilterFamily: Set<String>] = [:]

    var trimmedQuery: String? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var activeFamilies: [FilterFamily] {
        FilterFamily.allCases.filter { !values(of: $0).isEmpty }
    }

    var isEmpty: Bool { trimmedQuery == nil && activeFamilies.isEmpty }

    func values(of family: FilterFamily) -> Set<String> {
        selections[family] ?? []
    }

    mutating func toggle(_ value: String, in family: FilterFamily) {
        var values = values(of: family)
        if values.contains(value) {
            values.remove(value)
        } else {
            values.insert(value)
        }
        selections[family] = values.isEmpty ? nil : values
    }

    mutating func clear(_ family: FilterFamily) {
        selections[family] = nil
    }

    func clauses() -> (sql: [String], parameters: [SQLiteValue]) {
        var sql: [String] = []
        var parameters: [SQLiteValue] = []
        for family in activeFamilies {
            let values = values(of: family).sorted()
            let marks = Array(repeating: "?", count: values.count).joined(separator: ", ")
            switch family {
            case .form: sql.append("w.form IN (\(marks))")
            case .genre: sql.append("w.genre IN (\(marks))")
            case .era: sql.append("c.epoch IN (\(marks))")
            case .composer: sql.append("w.composer_id IN (\(marks))")
            case .instrument:
                let isSolo =
                    "EXISTS (SELECT 1 FROM work_solo_instruments AS s WHERE s.work_id = w.id AND s.name IN (\(marks)))"
                let isListed =
                    "EXISTS (SELECT 1 FROM work_instruments AS i WHERE i.work_id = w.id AND i.name IN (\(marks)))"
                let hasSoloist = "EXISTS (SELECT 1 FROM work_solo_instruments AS s WHERE s.work_id = w.id)"
                let listedApplies =
                    self.values(of: .form).contains(Self.soloistForm)
                    ? "(w.form <> '\(Self.soloistForm)' OR NOT \(hasSoloist)) AND " : ""
                sql.append("(\(isSolo) OR (\(listedApplies)\(isListed)))")
                parameters += values.map(SQLiteValue.text)
            }
            parameters += values.map(SQLiteValue.text)
        }
        return (sql, parameters)
    }
}
