import Foundation
import SQLite3

nonisolated struct SQLiteError: Error, Equatable, CustomStringConvertible {
    let code: Int32
    let message: String

    var description: String { "SQLite error \(code): \(message)" }
}

nonisolated enum SQLiteValue: Equatable {
    case integer(Int64)
    case real(Double)
    case text(String)
}

nonisolated struct SQLiteRow {
    fileprivate let statement: OpaquePointer

    func text(_ column: Int32) -> String? {
        sqlite3_column_text(statement, column).map { String(cString: $0) }
    }

    func requiredText(_ column: Int32) -> String {
        text(column) ?? ""
    }

    func integer(_ column: Int32) -> Int? {
        sqlite3_column_type(statement, column) == SQLITE_NULL ? nil : Int(sqlite3_column_int64(statement, column))
    }

    func flag(_ column: Int32) -> Bool {
        sqlite3_column_int64(statement, column) != 0
    }
}

nonisolated final class SQLiteDatabase {
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private let handle: OpaquePointer

    init(readOnlyFileAt url: URL) throws {
        var components = URLComponents()
        components.scheme = "file"
        components.path = url.path
        components.queryItems = [URLQueryItem(name: "immutable", value: "1")]
        var opened: OpaquePointer?
        let code = sqlite3_open_v2(
            components.string ?? url.path, &opened, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil
        )
        guard code == SQLITE_OK, let opened else {
            let message = opened.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open \(url.lastPathComponent)"
            sqlite3_close(opened)
            throw SQLiteError(code: code, message: message)
        }
        handle = opened
    }

    deinit {
        sqlite3_close(handle)
    }

    func rows<Row>(
        _ sql: String,
        _ parameters: [SQLiteValue] = [],
        read: (SQLiteRow) throws -> Row
    ) throws -> [Row] {
        var prepared: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &prepared, nil) == SQLITE_OK, let statement = prepared else {
            throw lastError()
        }
        defer { sqlite3_finalize(statement) }
        for (offset, parameter) in parameters.enumerated() {
            guard bind(parameter, at: Int32(offset + 1), in: statement) == SQLITE_OK else { throw lastError() }
        }
        var found: [Row] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: found.append(try read(SQLiteRow(statement: statement)))
            case SQLITE_DONE: return found
            default: throw lastError()
            }
        }
    }

    private func bind(_ value: SQLiteValue, at index: Int32, in statement: OpaquePointer) -> Int32 {
        switch value {
        case .integer(let number): sqlite3_bind_int64(statement, index, number)
        case .real(let number): sqlite3_bind_double(statement, index, number)
        case .text(let string): sqlite3_bind_text(statement, index, string, -1, Self.transient)
        }
    }

    private func lastError() -> SQLiteError {
        SQLiteError(code: sqlite3_errcode(handle), message: String(cString: sqlite3_errmsg(handle)))
    }
}
