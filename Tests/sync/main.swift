import Foundation
import Network
var failed = 0, passed = 0
func check(_ n: String, _ ok: Bool, _ d: @autoclosure () -> String = "") { if ok { passed += 1; print("PASS", n) } else { failed += 1; print("FAIL", n, "|", d()) } }
let root = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("sync-\(getpid())")
func device(_ n: String) throws -> SyncData { let s = try SyncData(store: Store(directory: root.appendingPathComponent(n))); try s.store.run("PRAGMA synchronous=OFF"); return s }
/// The real tables, without the parts that belong to one device.
func content(_ d: SyncData) throws -> [String] {
    try ["SELECT 't'||day||item x FROM ticks", "SELECT 'w'||week||'.'||position||done_on x FROM workouts", "SELECT 'n'||week||'.'||position||done_on x FROM workouts75", "SELECT 'd'||task||done_on x FROM due", "SELECT 'h'||day||body x FROM thoughts", "SELECT 'l'||day||field||value x FROM log", "SELECT 'm'||day||mma x FROM days", "SELECT 's'||name||value x FROM settings WHERE name LIKE 'early.%' OR name='jump'"].flatMap { try d.store.rows($0).map { $0["x"]! } }.sorted()
}
func sync(_ phone: SyncData, _ mac: SyncData, lost: Bool = false, during: () throws -> Void = {}) throws { let s = try phone.all(), r = try mac.merge(s).reply; try during(); if !lost { _ = try phone.finish(sent: s, reply: r) } }
func one(_ d: SyncData, _ q: String) throws -> String? { try d.store.rows(q).first?.values.first }
let day = "2026-12-28"

setvbuf(stdout, nil, _IOLBF, 0)
let mac = try device("mac"), phone = try device("phone")
try mac.store.run("INSERT INTO ticks VALUES(?,?)", [day, "sleep"]); try phone.store.run("INSERT INTO ticks VALUES(?,?)", [day, "reading"])
try phone.store.run("INSERT INTO workouts VALUES('1','0',?)", [day]); try mac.store.run("INSERT INTO settings VALUES('desktop','0')")
try sync(phone, mac)
check("Ticks made on each device reach the other", try content(mac) == content(phone) && content(mac).count == 3)
check("A device's own settings stay on it", try one(phone, "SELECT value FROM settings WHERE name='desktop'") == nil)
try phone.store.run("DELETE FROM ticks WHERE item='sleep'"); try sync(phone, mac)
check("Unticking travels too", try one(mac, "SELECT item FROM ticks WHERE item='sleep'") == nil && one(mac, "SELECT item FROM ticks") == "reading")
try sync(phone, mac); let quiet = try mac.merge(phone.all())
check("Nothing changed, nothing sent", quiet.reply.isEmpty && quiet.changed.isEmpty)
try mac.store.run("INSERT OR REPLACE INTO log VALUES(?,?,?)", [day, "work", "Mac: wrote report"]); usleep(3000); try phone.store.run("INSERT OR REPLACE INTO log VALUES(?,?,?)", [day, "work", "Phone: call with 👍 राम"])
try mac.store.run("INSERT OR REPLACE INTO log VALUES(?,?,?)", [day, "spent", "100"]); usleep(3000); try phone.store.run("INSERT OR REPLACE INTO log VALUES(?,?,?)", [day, "spent", "250"])
try sync(phone, mac)
check("Same box written on both: both texts are kept", try one(phone, "SELECT value FROM log WHERE field='work'") == "Mac: wrote report\nPhone: call with 👍 राम" && content(mac) == content(phone))
check("Same amount changed on both: the latest wins", try one(mac, "SELECT value FROM log WHERE field='spent'") == "250")
try mac.store.run("DELETE FROM log WHERE field='work'"); try phone.store.run("INSERT OR REPLACE INTO log VALUES(?,?,?)", [day, "work", "kept"]); try sync(phone, mac)
check("Deleted on one, edited on the other: the writing stays", try one(mac, "SELECT value FROM log WHERE field='work'") == "kept" && content(mac) == content(phone))
try phone.store.run("INSERT INTO thoughts VALUES(?,?)", [day, "a"]); try sync(phone, mac, lost: true); try phone.store.run("UPDATE thoughts SET body='a b'"); try sync(phone, mac)
check("Connection lost halfway: the next sync repairs it, without doubling text", try one(mac, "SELECT body FROM thoughts") == "a b" && content(mac) == content(phone))
try mac.store.run("UPDATE thoughts SET body='from mac'"); try sync(phone, mac, during: { try phone.store.run("UPDATE thoughts SET body='typed during sync'") }); try sync(phone, mac)
check("Typing during a sync is not lost", try one(mac, "SELECT body FROM thoughts")!.contains("typed during sync") && content(mac) == content(phone))
let old = try Store(directory: root.appendingPathComponent("old")); try old.run("INSERT INTO ticks VALUES(?,?)", [day, "hair"]); try old.run("INSERT INTO thoughts VALUES(?,?)", [day, "before sync existed"])
let upgraded = try SyncData(store: old); let fresh = try device("fresh"); try sync(fresh, upgraded)
check("Data saved before syncing existed is included", try content(fresh) == content(upgraded) && content(fresh).count == 2)
check("Opening the data again changes nothing", try { let a = try upgraded.all().count; let b = try SyncData(store: old).all(); return a == b.count && b.allSatisfy { $0.at == 1 } }())

// moving from version 1.5: old workout ticks stay where they are and never become ticks of the new plan
let m15 = try device("m15"), p15 = try device("p15")
try m15.store.run("INSERT INTO workouts VALUES('1','0',?)", [day]); try p15.store.run("INSERT INTO workouts75 VALUES('1','0','2026-12-30')")
for (e, r) in [("INSERT", "NEW"), ("UPDATE", "NEW"), ("DELETE", "OLD")] { try m15.store.run("DROP TRIGGER sync_settings_\(e)"); try m15.store.run("CREATE TRIGGER sync_settings_\(e) AFTER \(e) ON settings WHEN \(r).name LIKE 'early.%' BEGIN SELECT 1; END") }
let m20 = try SyncData(store: m15.store); try m20.store.run("INSERT INTO settings VALUES('jump','30|2027-01-02')"); try sync(p15, m20)
check("Old and new workout ticks sync side by side, never mixed", try one(p15, "SELECT done_on FROM workouts") == day && one(m20, "SELECT done_on FROM workouts75") == "2026-12-30" && one(m20, "SELECT count(*) FROM workouts75") == "1")
check("A jump to another week reaches the other device, also after updating from 1.5", try one(p15, "SELECT value FROM settings WHERE name='jump'") == "30|2027-01-02" && content(p15) == content(m20))
try p15.store.run("DELETE FROM settings WHERE name='jump'"); try sync(p15, m20)
check("Going back from a jump syncs too", try one(m20, "SELECT value FROM settings WHERE name='jump'") == nil)

// random use on a Mac and two phones, with dropouts and edits during syncs
var seed: UInt64 = 42; func rnd(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int((seed >> 33) % UInt64(n)) }
let hub = try device("hub"), p = [try device("p1"), try device("p2")]; var word = 0, texts: [String: String] = [:]
func edit(_ d: SyncData) throws {
    let dy = "2027-01-0\(rnd(4) + 1)"
    switch rnd(6) {
    case 0: try d.store.run("INSERT OR REPLACE INTO ticks VALUES(?,?)", [dy, "i\(rnd(3))"])
    case 1: try d.store.run("DELETE FROM ticks WHERE day=? AND item=?", [dy, "i\(rnd(3))"])
    case 2: try d.store.run("INSERT OR REPLACE INTO workouts75 VALUES('1',?,?)", ["\(rnd(3))", dy])
    case 3: try d.store.run("DELETE FROM workouts75 WHERE position=?", ["\(rnd(3))"])
    case 4: try d.store.run("INSERT OR REPLACE INTO days(day,mma) VALUES(?,?)", [dy, "\(rnd(2))"])
    default: word += 1; let w = "<w\(word)>", was = try one(d, "SELECT value FROM log WHERE field='creative' AND day='\(dy)'"); try d.store.run("INSERT OR REPLACE INTO log VALUES(?,'creative',?)", [dy, (was.map { $0 + " " } ?? "") + w]); texts[w] = dy
    }
}
for _ in 0..<1500 { let d = [hub, p[0], p[1]][rnd(3)]; try edit(d); if rnd(4) == 0 { let x = p[rnd(2)]; try sync(x, hub, lost: rnd(4) == 0, during: { if rnd(3) == 0 { try edit(x) } }) } }
for _ in 0..<2 { for x in p { try sync(x, hub) } }
let end = try content(hub)
check("1,500 random edits on 3 devices end up identical", try content(p[0]) == end && content(p[1]) == end)
let gone = try texts.filter { w, dy in try !(one(hub, "SELECT value FROM log WHERE field='creative' AND day='\(dy)'") ?? "").contains(w) }
check("None of the \(texts.count) things written were lost", gone.isEmpty, "\(gone.count) lost")

// the real encrypted connection, on this Mac only
let code = PairingCode.new(), key = PairingCode.key(code), server = SyncServer(), a = try device("na"), b = try device("nb")
check("Pairing code looks right and typing it loosely works", code.count == 14 && PairingCode.key(code.lowercased().replacingOccurrences(of: "-", with: " ")) == key && PairingCode.key(PairingCode.new()) != key)
for i in 0..<5000 { try a.store.run("INSERT INTO ticks VALUES(?,?)", ["2027-01-01", "x\(i)"]) }; try b.store.run("INSERT INTO thoughts VALUES(?,?)", [day, "secret words"])
func wait(_ t: TimeInterval, _ f: () -> Bool) { let e = Date().addingTimeInterval(t); while !f() && Date() < e { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) } }
var port: NWEndpoint.Port?, asked = 0
try server.start(key: key, name: "test", localOnly: true, ready: { port = $0 }) { m, reply in asked += 1; reply((try? a.merge(m.records).reply).map { SyncMessage(records: $0) }) }
wait(5) { port != nil }
func go(_ k: Data, _ to: NWEndpoint.Port) -> Result<[Rec], Error>? { var r: Result<[Rec], Error>?; SyncClient.sync(b, to: .hostPort(host: "127.0.0.1", port: to), key: k, timeout: 5) { r = $0 }; wait(8) { r != nil }; return r }
if let port {
    let bad = go(PairingCode.key("WRNG-CDEE-2222"), port); check("A wrong code is refused before any data moves", { if case .failure = bad { return true }; return false }() && asked == 0, "\(String(describing: bad)) asked \(asked)")
    check("The refused try changed nothing", try content(b).count == 1)
    let t0 = Date(), ok = go(key, port), took = Date().timeIntervalSince(t0)
    check("The right code syncs 5,000 ticks in \(String(format: "%.1f", took)) s", try { if case .success = ok { return try content(a) == content(b) && content(a).count == 5001 }; return false }(), "\(String(describing: ok))".prefix(300).description)
    server.stop(); wait(0.3) { false }; let off = go(key, port); check("Mac app closed: the phone gets an error, not a hang", { if case .failure = off { return true }; return false }())
} else { check("The connection opened", false) }
print("\(passed) passed, \(failed) failed"); exit(failed == 0 ? 0 : 1)
