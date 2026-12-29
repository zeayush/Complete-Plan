import Foundation

/// One saved fact and its latest version. `value` is nil when it was removed. `base` is the version the phone last agreed with the Mac.
struct Rec: Codable, Equatable {
    var kind: String, key: String, value: String?, at: Int64, dev: String, base: String?
    var version: String { "\(at)|\(dev)" }
    var id: String { kind + "\u{1}" + key }
}
struct SyncMessage: Codable { var format = 1; var records: [Rec] }

/// Records every change to the app's tables, by database trigger, so nothing in the app can forget to.
/// The Mac is the hub: it merges what a phone sends and answers with whatever the phone should change.
final class SyncData {
    let store: Store
    private struct Table { let name: String, key: [String], value: String; var only = "1" ; let columns: [String] }
    private static let tables = [
        Table(name: "ticks", key: ["day", "item"], value: "'1'", columns: ["day", "item"]),
        Table(name: "workouts", key: ["week", "position"], value: "R.done_on", columns: ["week", "position", "done_on"]),
        Table(name: "workouts75", key: ["week", "position"], value: "R.done_on", columns: ["week", "position", "done_on"]),
        Table(name: "due", key: ["task", "done_on"], value: "'1'", columns: ["task", "done_on"]),
        Table(name: "thoughts", key: ["day"], value: "R.body", columns: ["day", "body"]),
        Table(name: "log", key: ["day", "field"], value: "R.value", columns: ["day", "field", "value"]),
        Table(name: "days", key: ["day"], value: "coalesce(R.mma,'0')", columns: ["day", "mma"]),
        Table(name: "settings", key: ["name"], value: "R.value", only: "(R.name LIKE 'early.%' OR R.name='jump')", columns: ["name", "value"])]   // other settings belong to one device
    private static let now = "CAST((julianday('now')-2440587.5)*86400000 AS INTEGER)"

    init(store: Store) throws {
        self.store = store
        try store.run("CREATE TABLE IF NOT EXISTS syncmeta(name TEXT PRIMARY KEY, value TEXT)")
        try store.run("CREATE TABLE IF NOT EXISTS sync(kind TEXT, key TEXT, value TEXT, at INTEGER, dev TEXT, base TEXT, PRIMARY KEY(kind,key))")
        try store.run("INSERT OR IGNORE INTO syncmeta VALUES('dev',?)", [String(UUID().uuidString.prefix(8))])
        try store.run("DELETE FROM syncmeta WHERE name='applying'")
        for t in SyncData.tables {
            let key = { (r: String) in t.key.map { "\(r).\($0)" }.joined(separator: "||char(1)||") }
            let sub = { (s: String, r: String) in s.replacingOccurrences(of: "R.", with: r + ".") }
            // Whatever was saved before syncing existed counts as very old.
            try store.run("INSERT OR IGNORE INTO sync SELECT '\(t.name)',\(key("x")),\(sub(t.value, "x")),1,(SELECT value FROM syncmeta WHERE name='dev'),NULL FROM \(t.name) x WHERE \(sub(t.only, "x"))")
            for (event, row, value) in [("INSERT", "NEW", sub(t.value, "NEW")), ("UPDATE", "NEW", sub(t.value, "NEW")), ("DELETE", "OLD", "NULL")] {
                if t.name == "settings" { try store.run("DROP TRIGGER IF EXISTS sync_settings_\(event)") }   // versions before 2.0 left out "jump"
                let match = "kind='\(t.name)' AND key=\(key(row))"
                try store.run("""
                CREATE TRIGGER IF NOT EXISTS sync_\(t.name)_\(event) AFTER \(event) ON \(t.name) WHEN \(sub(t.only, row)) AND NOT EXISTS(SELECT 1 FROM syncmeta WHERE name='applying') BEGIN
                  UPDATE sync SET value=\(value), at=max(\(SyncData.now),at+1), dev=(SELECT value FROM syncmeta WHERE name='dev') WHERE \(match) AND value IS NOT \(value);
                  INSERT INTO sync SELECT '\(t.name)',\(key(row)),\(value),\(SyncData.now),(SELECT value FROM syncmeta WHERE name='dev'),NULL WHERE NOT EXISTS(SELECT 1 FROM sync WHERE \(match));
                END
                """)
            }
        }
    }
    static func shared(_ setting: String) -> Bool { setting.hasPrefix("early.") || setting == "jump" }
    var device: String { get throws { try store.rows("SELECT value FROM syncmeta WHERE name='dev'")[0]["value"]! } }
    func all() throws -> [Rec] {
        try store.rows("SELECT * FROM sync").map { Rec(kind: $0["kind"]!, key: $0["key"]!, value: $0["value"], at: Int64($0["at"]!)!, dev: $0["dev"]!, base: $0["base"]) }
    }
    private func transaction(_ body: () throws -> Void) throws {
        try store.run("BEGIN IMMEDIATE")
        do { try store.run("INSERT OR REPLACE INTO syncmeta VALUES('applying','1')"); try body(); try store.run("DELETE FROM syncmeta WHERE name='applying'"); try store.run("COMMIT") }
        catch { try? store.run("ROLLBACK"); throw error }
    }
    /// Writes a record into its own table. An unknown kind, from a newer version, is ignored.
    private func apply(_ r: Rec) throws {
        guard let t = SyncData.tables.first(where: { $0.name == r.kind }) else { return }
        let k = r.key.components(separatedBy: "\u{1}")
        guard k.count == t.key.count, r.kind != "settings" || SyncData.shared(r.key) else { return }
        if let v = r.value {
            let vals = k + (t.columns.count > t.key.count ? [v] : [])
            if t.name == "days" { try store.run("INSERT OR IGNORE INTO days(day,mma) VALUES(?,?)", vals); try store.run("UPDATE days SET mma=? WHERE day=?", [v, k[0]]) }
            else { try store.run("INSERT OR REPLACE INTO \(t.name)(\(t.columns.joined(separator: ","))) VALUES(\(vals.map { _ in "?" }.joined(separator: ",")))", vals) }
        } else { try store.run("DELETE FROM \(t.name) WHERE " + t.key.map { "\($0)=?" }.joined(separator: " AND "), k) }
        try store.run("INSERT OR REPLACE INTO sync VALUES(?,?,?,?,?,?)", [r.kind, r.key, r.value, String(r.at), r.dev, r.base])
    }

    // MARK: merging

    static func isWriting(_ r: Rec) -> Bool { r.kind == "thoughts" || r.kind == "log" && ["work", "content", "creative"].contains(r.key.components(separatedBy: "\u{1}").last!) }
    /// Both sides changed the same thing. The newest wins, except that writing is never thrown away.
    static func resolve(_ a: Rec, _ b: Rec, hub: String) -> Rec {
        let (old, new) = (a.at, a.dev) < (b.at, b.dev) ? (a, b) : (b, a)
        guard isWriting(a), let x = old.value, x != new.value else { return new }
        guard let y = new.value else { return Rec(kind: a.kind, key: a.key, value: x, at: new.at + 1, dev: hub, base: nil) }
        if y.contains(x) { return new }
        return Rec(kind: a.kind, key: a.key, value: x.contains(y) ? x : x + "\n" + y, at: new.at + 1, dev: hub, base: nil)
    }
    /// On the Mac. Returns what the phone should change, and the records that changed here.
    func merge(_ incoming: [Rec]) throws -> (reply: [Rec], changed: [Rec]) {
        let me = try device
        var mine = Dictionary(uniqueKeysWithValues: try all().map { ($0.id, $0) }), reply: [Rec] = [], changed: [Rec] = []
        for r in incoming where SyncData.tables.contains(where: { $0.name == r.kind }) {
            var win = r
            if let l = mine.removeValue(forKey: r.id) {
                if l.version == r.version { continue }
                win = l.version == r.base ? r : r.version == r.base ? l : SyncData.resolve(l, r, hub: me)
                if win.version != l.version { changed.append(win) }
            } else { changed.append(r) }
            if win.version != r.version { reply.append(win) }
        }
        reply += mine.values   // the phone has never seen these
        try transaction { for var c in changed { c.base = nil; try apply(c) } }
        return (reply.map { var x = $0; x.base = nil; return x }, changed)
    }
    /// On the phone, with the Mac's answer to `sent`. Anything edited while the sync was running is left for the next one.
    func finish(sent: [Rec], reply: [Rec]) throws -> [Rec] {
        let now = Dictionary(uniqueKeysWithValues: try all().map { ($0.id, $0) }), was = Dictionary(uniqueKeysWithValues: sent.map { ($0.id, $0) })
        var changed: [Rec] = []
        try transaction {
            let answered = Set(reply.map(\.id))
            for s in sent where !answered.contains(s.id) { try store.run("UPDATE sync SET base=? WHERE kind=? AND key=?", [s.version, s.kind, s.key]) }
            for var r in reply where now[r.id]?.version == was[r.id]?.version { r.base = r.version; try apply(r); changed.append(r) }
        }
        return changed
    }
}
