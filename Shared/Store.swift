import Foundation
import SQLite3

/// Small SQLite wrapper. The file lives in Application Support, outside the app, so app updates never touch it.
final class Store {
    struct Failure: LocalizedError { let errorDescription: String? }
    private var db: OpaquePointer?
    let file: URL
    static let tables = ["ticks", "workouts", "workouts75", "days", "thoughts", "log", "due", "snapshots", "settings"]
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = directory.appendingPathComponent("complete-plan.sqlite")
        guard sqlite3_open(file.path, &db) == SQLITE_OK else { throw error() }
        sqlite3_busy_timeout(db, 3000)
        _ = try rows("PRAGMA journal_mode=WAL")
        try run("PRAGMA synchronous=FULL")
        for sql in ["CREATE TABLE IF NOT EXISTS ticks(day TEXT, item TEXT, PRIMARY KEY(day,item))",
                    "CREATE TABLE IF NOT EXISTS workouts(week TEXT, position TEXT, done_on TEXT, PRIMARY KEY(week,position))",
                    // "workouts" holds the ticks of the plan before this one and is never written to again. The week numbers mean something else now.
                    "CREATE TABLE IF NOT EXISTS workouts75(week TEXT, position TEXT, done_on TEXT, PRIMARY KEY(week,position))",
                    "CREATE TABLE IF NOT EXISTS days(day TEXT PRIMARY KEY, timing TEXT, mma TEXT, picks TEXT)",
                    "CREATE TABLE IF NOT EXISTS thoughts(day TEXT PRIMARY KEY, body TEXT)",
                    "CREATE TABLE IF NOT EXISTS log(day TEXT, field TEXT, value TEXT, PRIMARY KEY(day,field))",
                    "CREATE TABLE IF NOT EXISTS due(task TEXT, done_on TEXT, PRIMARY KEY(task,done_on))",
                    "CREATE TABLE IF NOT EXISTS snapshots(day TEXT PRIMARY KEY, sections TEXT)",
                    "CREATE TABLE IF NOT EXISTS settings(name TEXT PRIMARY KEY, value TEXT)"] { try run(sql) }
    }
    deinit { sqlite3_close(db) }
    private func error() -> Failure { Failure(errorDescription: db.map { String(cString: sqlite3_errmsg($0)) } ?? "The data file could not be opened.") }

    func run(_ sql: String, _ args: [String?] = []) throws { _ = try rows(sql, args) }
    @discardableResult
    func rows(_ sql: String, _ args: [String?] = []) throws -> [[String: String]] {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { throw error() }
        defer { sqlite3_finalize(st) }
        for (i, a) in args.enumerated() {
            let n = Int32(i + 1)
            let ok = a.map { sqlite3_bind_text(st, n, $0, -1, Store.transient) } ?? sqlite3_bind_null(st, n)
            guard ok == SQLITE_OK else { throw error() }
        }
        var out: [[String: String]] = []
        while true {
            let r = sqlite3_step(st)
            if r == SQLITE_DONE { return out }
            guard r == SQLITE_ROW else { throw error() }
            var row: [String: String] = [:]
            for c in 0..<sqlite3_column_count(st) where sqlite3_column_type(st, c) != SQLITE_NULL {
                row[String(cString: sqlite3_column_name(st, c))] = String(cString: sqlite3_column_text(st, c))
            }
            out.append(row)
        }
    }
    /// Everything the app stores, as one readable JSON file.
    func backup(exportedAt: Date) throws -> Data {
        var t: [String: Any] = [:]
        for n in Store.tables { t[n] = try rows("SELECT * FROM \(n)") }
        let top: [String: Any] = ["app": "Complete Plan", "format": 1, "exported_at": ISO8601DateFormatter().string(from: exportedAt), "tables": t]
        return try JSONSerialization.data(withJSONObject: top, options: [.prettyPrinted, .sortedKeys])
    }
}
