#if os(macOS)
import AppKit
#endif
import SwiftUI

enum Clock {
    static var offset: TimeInterval = 0      // only ever changed by the test build
    static var now: Date { Date().addingTimeInterval(offset) }
}

enum Screen: String, CaseIterable, Identifiable {
    case summary = "Summary", today = "Today", gym = "Gym", plan = "Food + care", expenditure = "Expenditure", settings = "Settings"
    var id: String { rawValue }
    var icon: String { ["Summary": "calendar", "Today": "checklist", "Gym": "dumbbell.fill", "Food + care": "fork.knife", "Expenditure": "chart.xyaxis.line", "Settings": "gearshape"][rawValue]! }
}
struct WorkoutRef: Identifiable, Equatable { let week: Int, index: Int; var id: String { "\(week).\(index)" } }

@MainActor
final class Model: ObservableObject {
    static let shared = Model()
    let plan: Plan
    private(set) var store: Store?
    @Published private(set) var today: Day
    @Published private(set) var ticks: [Day: Set<String>] = [:]
    @Published private(set) var workouts: [String: Day] = [:]
    /// Ticks from the plan before this one. Never changed.
    @Published private(set) var oldWorkouts: [String: Day] = [:]
    /// Set by "Do another today".
    @Published private var another: (day: Day, after: Int)?
    /// The month on the Summary. Nil is the current one.
    @Published var month: Day?
    @Published private(set) var thoughts: [Day: String] = [:]
    /// The daily boxes other than Thoughts, by day and then field.
    @Published private(set) var log: [Day: [String: String]] = [:]
    @Published private(set) var dueDone: [String: Set<Day>] = [:]
    @Published private(set) var settings: [String: String] = [:]
    @Published var problem: String?
    /// The Mac opens on the Summary, the iPhone on Today.
    #if os(macOS)
    @Published var screen: Screen = .summary
    #else
    @Published var screen: Screen = .today
    #endif
    /// The past day opened from the Summary.
    @Published var openDay: Day?
    @Published var detail: WorkoutRef?
    private var snapshots: [Day: [Item]] = [:]
    private var midnight: Timer?
    private var tallyCache: [Day: DayTally]?
    var onChange: () -> Void = {}            // used by the test build
    var mainReady = false
    /// Until the main window has appeared once, ask macOS to reopen the app, which creates the window.
    #if os(macOS)
    var openMain: () -> Void = { NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: NSWorkspace.OpenConfiguration()) }
    #else
    var openMain: () -> Void = {}
    #endif
    /// Keeps track of changes for syncing. Nil if the data could not be opened.
    private(set) var sync: SyncData?

    static var dataDirectory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Complete Plan")

    private init() {
        guard let url = Bundle.main.url(forResource: "plan", withExtension: "json"), var p = try? Plan.load(url) else {
            fatalError("plan.json is missing from the app")
        }
        if let u = Bundle.main.url(forResource: "runs", withExtension: "json"), let r = try? Plan.loadRuns(u) { p.runs = r }
        plan = p; today = Day(Clock.now)
        do { let s = try Store(directory: Model.dataDirectory); store = s; try load(s); sync = try SyncData(store: s) }
        catch { store = nil; problem = "Your saved data could not be opened, so nothing you change now will be kept. \(error.localizedDescription)" }
        saveSnapshot(); savePastLists(); armMidnight()
        let nc = NotificationCenter.default, check: (Notification) -> Void = { _ in Task { @MainActor in Model.shared.checkDate() } }
        #if os(macOS)
        let names: [Notification.Name] = [.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange, NSApplication.didBecomeActiveNotification]
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: check)
        #else
        let names: [Notification.Name] = [.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange, UIApplication.didBecomeActiveNotification, UIApplication.significantTimeChangeNotification]
        #endif
        for n in names {
            nc.addObserver(forName: n, object: nil, queue: .main, using: check)
        }
    }
    /// Every day since the app's first one. There is no last day.
    var allDays: [Day] { today < Plan.begins ? [] : (0...today.days(since: Plan.begins)).map { Plan.begins.adding(days: $0) } }

    /// Reads everything again after a sync. Saved lists from the first affected day on are made again, because the next workout may differ.
    func reload(after changed: [Rec]) {
        guard let store, !changed.isEmpty else { return }
        let was = (workouts, settings)
        ticks = [:]; workouts = [:]; oldWorkouts = [:]; thoughts = [:]; log = [:]; dueDone = [:]; settings = [:]; snapshots = [:]
        do { try load(store) } catch { problem = "The synced data could not be read. \(error.localizedDescription)" }
        let since = { (v: String?) in v.flatMap { Day(String($0.split(separator: "|").last ?? "")) } }
        let from = changed.flatMap { r -> [Day?] in
            let k = r.key.components(separatedBy: "\u{1}")
            switch r.kind {
            case "workouts75": let id = k.joined(separator: "."); return [was.0[id], workouts[id]]
            case "due": return [Day(k.last!)]
            case "settings": return [since(was.1[k[0]]), since(settings[k[0]])]
            default: return []
            }
        }.compactMap { $0 }.min()
        if let from { remake(from: from) }
        savePastLists(); self.changed()
    }
    /// Makes the saved lists of past days again after a change that reaches back. Lists saved by the plan before this one stay as they are.
    private func remake(from: Day) {
        guard from < today else { return }
        let b = builder
        for (d, s) in snapshots where d >= from && d < today && !s.contains(where: \.isOld) { save(b.build(d), for: d) }
    }
    /// Freezes past days this device wasn't open on, or learned about by syncing, so a later change to the checklist can't alter them.
    private func savePastLists() {
        guard let first = firstUsed else { return }
        let b = builder; for d in allDays where d >= first && d < today && snapshots[d] == nil { save(b.build(d), for: d) }
    }
    private func save(_ s: [Item], for d: Day) {
        guard snapshots[d] != s, let j = try? JSONEncoder().encode(s) else { return }
        snapshots[d] = s; write("INSERT OR REPLACE INTO snapshots VALUES(?,?)", [d.description, String(data: j, encoding: .utf8)])
    }
    private func load(_ s: Store) throws {
        for r in try s.rows("SELECT * FROM ticks") { if let d = Day(r["day"] ?? ""), let i = r["item"] { ticks[d, default: []].insert(i) } }
        for (table, path) in [("workouts75", \Model.workouts), ("workouts", \Model.oldWorkouts)] as [(String, ReferenceWritableKeyPath<Model, [String: Day]>)] {
            for r in try s.rows("SELECT * FROM \(table)") { if let d = Day(r["done_on"] ?? ""), let w = r["week"], let p = r["position"] { self[keyPath: path]["\(w).\(p)"] = d } }
        }
        for r in try s.rows("SELECT * FROM thoughts") { if let d = Day(r["day"] ?? "") { thoughts[d] = r["body"] } }
        for r in try s.rows("SELECT * FROM log") { if let d = Day(r["day"] ?? ""), let f = r["field"] { log[d, default: [:]][f] = r["value"] } }
        for r in try s.rows("SELECT * FROM due") { if let d = Day(r["done_on"] ?? "") { dueDone[r["task"]!, default: []].insert(d) } }
        for r in try s.rows("SELECT * FROM settings") { settings[r["name"]!] = r["value"] }
        for r in try s.rows("SELECT * FROM snapshots") {
            // A list saved by version 1.0 has another shape. It is skipped here and that day is built again.
            if let d = Day(r["day"] ?? ""), let j = r["sections"]?.data(using: .utf8) { snapshots[d] = try? JSONDecoder().decode([Item].self, from: j) }
        }
    }
    private func write(_ sql: String, _ args: [String?]) {
        guard let store else { return }
        do { try store.run(sql, args) } catch { problem = "The last change could not be saved. \(error.localizedDescription)" }
    }

    // MARK: date

    func checkDate() {
        let d = Day(Clock.now)
        if d != today { today = d; changed(); savePastLists() }
        armMidnight()
    }
    private func armMidnight() {
        midnight?.invalidate()
        let fire = today.adding(days: 1).localStart.addingTimeInterval(0.2 - Clock.offset)
        let t = Timer(fire: fire, interval: 0, repeats: false) { _ in Task { @MainActor in Model.shared.checkDate() } }
        t.tolerance = 0; RunLoop.main.add(t, forMode: .common); midnight = t
    }

    // MARK: checklist

    var builder: DayBuilder {
        var b = DayBuilder(plan: plan)
        b.dueDone = dueDone; b.workoutDone = workouts; b.another = another; b.jump = jump
        b.mmaDone = Set(ticks.filter { $0.value.contains("mma") }.keys)
        for u in Unlock.all { if let d = settings["early." + u.id].flatMap({ Day($0) }) { b.early[u.id] = d } }
        return b
    }
    /// The week jumped to in the Gym tab, saved as "30|2027-05-01".
    var jump: (week: Int, since: Day)? {
        guard let p = settings["jump"]?.split(separator: "|"), p.count == 2, let w = Int(p[0]), let d = Day(String(p[1])), plan.weeks.indices.contains(w - 1) else { return nil }
        return (w, d)
    }
    func jump(to week: Int?) { set("jump", week.map { "\($0)|\(today)" }) }
    func doAnother() { another = (today, builder.done(on: today).count); changed() }
    var canDoAnother: Bool { let b = builder; return !b.done(on: today).isEmpty && b.workouts(on: today).count == b.done(on: today).count && b.next(on: today) != nil }

    /// Past days show the list exactly as it was; today is always freshly built. From the plan before this one, only ticked workouts are shown.
    func items(_ d: Day) -> [Item] {
        var s = d < today ? snapshots[d] ?? builder.build(d) : builder.build(d)
        s.removeAll { $0.isOld }
        s.insert(contentsOf: old(on: d).map { Item(id: "workout." + $0, title: plan.oldLabels[$0] ?? "Workout", note: "Old plan") }, at: min(3, s.count))
        return d < today ? DayBuilder.withCooldown(s, mma: ticks[d]?.contains("mma") ?? false) : s
    }
    private func old(on d: Day) -> [String] { oldWorkouts.filter { $0.value == d }.keys.sorted() }
    /// What training was done on a day, by name.
    func trained(on d: Day) -> [String] {
        old(on: d).compactMap { plan.oldLabels[$0] } + builder.done(on: d).map(\.workout.label) + (ticks[d]?.contains("mma") == true ? ["MMA"] : [])
    }
    private func saveSnapshot() {
        let s = builder.build(today)
        if !s.isEmpty { save(s, for: today) }
    }
    private func changed() { saveSnapshot(); tallyCache = nil; onChange() }

    private var firstUsed: Day? {
        Set(ticks.filter { !$0.value.isEmpty }.keys).union(workouts.values).union(oldWorkouts.values).union(dueDone.values.flatMap { $0 }).union(thoughts.keys).union(log.filter { !$0.value.isEmpty }.keys).min().map { max(Plan.begins, $0) }
    }
    /// Every day from the first one used up to today. Days before that stay blank.
    var tallies: [Day: DayTally] {
        if let c = tallyCache { return c }
        let start = firstUsed ?? today
        var out: [Day: DayTally] = [:]
        for d in allDays where d >= start && d <= today {
            out[d] = Tally.day(items: items(d), ticks: ticks[d] ?? [], trained: workouts.values.filter { $0 == d }.count + old(on: d).count, boxes: boxes(on: d), due: { self.dueDone[$0]?.contains(d) ?? false })
        }
        tallyCache = out; return out
    }
    func open(_ d: Day) {
        if d == today { openDay = nil; screen = .today } else if d < today, d >= Plan.begins { screen = .summary; openDay = d }
    }
    #if os(macOS)
    /// Opening the app always starts on the Summary. A window that is already open keeps its place.
    func openApp() {
        if !NSApp.windows.contains(where: { $0.title == "Complete Plan" && $0.isVisible }) { openDay = nil; screen = .summary }
        openMain()
    }
    #endif

    func isDone(_ i: Item, on d: Day) -> Bool {
        if i.isOld { return true }
        if let w = i.week, let n = i.index { return workouts["\(w).\(n)"] == d }
        if i.isDue { return dueDone[i.id]?.contains(d) ?? false }
        return ticks[d]?.contains(i.id) ?? false
    }
    func note(_ field: String, on d: Day) -> String { log[d]?[field] ?? "" }
    func setNote(_ field: String, _ text: String, on d: Day) {
        guard text != note(field, on: d) else { return }
        log[d, default: [:]][field] = text.isEmpty ? nil : text
        if text.isEmpty { write("DELETE FROM log WHERE day=? AND field=?", [d.description, field]) }
        tallyCache = nil; onChange()
        if !text.isEmpty { write("INSERT OR REPLACE INTO log VALUES(?,?,?)", [d.description, field, text]) }
    }
    var spending: [Spend] { log.compactMap { d, v in v["spent"].flatMap(Amount.parse).map { Spend(day: d, amount: $0) } }.sorted { $0.day < $1.day } }
    var unreadableSpending: [(Day, String)] { log.compactMap { d, v in v["spent"].flatMap { t in t.trimmingCharacters(in: .whitespaces).isEmpty || Amount.parse(t) != nil ? nil : (d, t) } }.sorted { $0.0 < $1.0 } }
    func startNow(_ id: String) { set("early." + id, today.description) }

    func toggle(_ i: Item, on d: Day) {
        if i.isOld { return }
        let done = isDone(i, on: d)
        if let w = i.week, let n = i.index { setWorkout(WorkoutRef(week: w, index: n), done: !done, on: d); return }
        if i.isDue {
            if done { dueDone[i.id]?.remove(d); write("DELETE FROM due WHERE task=? AND done_on=?", [i.id, d.description]) }
            else { dueDone[i.id, default: []].insert(d); write("INSERT OR REPLACE INTO due VALUES(?,?)", [i.id, d.description]) }
        } else if done { ticks[d]?.remove(i.id); write("DELETE FROM ticks WHERE day=? AND item=?", [d.description, i.id]) }
        else { ticks[d, default: []].insert(i.id); write("INSERT OR REPLACE INTO ticks VALUES(?,?)", [d.description, i.id]) }
        changed()
    }
    func setWorkout(_ r: WorkoutRef, done: Bool, on d: Day) {
        let from = [workouts[r.id], done ? d : nil].compactMap { $0 }.min()
        workouts[r.id] = done ? d : nil
        if done { write("INSERT OR REPLACE INTO workouts75 VALUES(?,?,?)", ["\(r.week)", "\(r.index)", d.description]) }
        else { write("DELETE FROM workouts75 WHERE week=? AND position=?", ["\(r.week)", "\(r.index)"]) }
        if let from { remake(from: from) }
        changed()
    }
    func setThoughts(_ text: String, on d: Day) {
        guard text != thoughts[d] ?? "" else { return }
        thoughts[d] = text.isEmpty ? nil : text
        if text.isEmpty { write("DELETE FROM thoughts WHERE day=?", [d.description]) }
        tallyCache = nil; onChange()
        if !text.isEmpty { write("INSERT OR REPLACE INTO thoughts VALUES(?,?)", [d.description, text]) }
    }
    func set(_ name: String, _ value: String?) {
        settings[name] = value
        if let value { write("INSERT OR REPLACE INTO settings VALUES(?,?)", [name, value]) } else { write("DELETE FROM settings WHERE name=?", [name]) }
        changed()
    }
    /// Work, Content and Creative count when something is written in them. Calories and protein count together, as Diet.
    static let written = ["work", "content", "creative"]
    func isWritten(_ field: String, on d: Day) -> Bool { !note(field, on: d).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    func dietDone(on d: Day) -> Bool { builder.diet(on: d).done(calories: note("calories", on: d), protein: note("protein", on: d)) }
    func boxes(on d: Day) -> Count { Count(done: Model.written.filter { isWritten($0, on: d) }.count + (dietDone(on: d) ? 1 : 0), total: Model.written.count + 1) }
    /// A workout and MMA only count once they are done, so a day without them can still be full.
    var progressToday: (done: Int, total: Int) {
        let i = items(today).filter { !($0.isWorkout || $0.id == "mma") || isDone($0, on: today) }; let b = i.isEmpty ? Count() : boxes(on: today)
        return (i.filter { isDone($0, on: today) }.count + b.done, i.count + b.total)
    }
    func showWorkout(_ r: WorkoutRef) { detail = r; openMain() }

    #if os(macOS)
    func exportBackup() {
        guard let store else { return }
        let p = NSSavePanel(); p.nameFieldStringValue = "Complete Plan backup \(today).json"; p.allowedContentTypes = [.json]
        guard p.runModal() == .OK, let url = p.url else { return }
        do { try store.backup(exportedAt: Clock.now).write(to: url, options: .atomic) }
        catch { problem = "The backup could not be saved. \(error.localizedDescription)" }
    }
    #endif
}
