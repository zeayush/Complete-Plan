import Foundation

// MARK: - Calendar day (no time, no time zone surprises)

struct Day: Hashable, Comparable, Codable, CustomStringConvertible {
    let y: Int, m: Int, d: Int
    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c
    }()
    init(_ y: Int, _ m: Int, _ d: Int) { self.y = y; self.m = m; self.d = d }
    init?(_ s: String) {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        self.init(p[0], p[1], p[2])
    }
    init(_ date: Date, zone: TimeZone = .current) {
        var c = Calendar(identifier: .gregorian); c.timeZone = zone
        let p = c.dateComponents([.year, .month, .day], from: date)
        self.init(p.year!, p.month!, p.day!)
    }
    private init(utcDate: Date) {
        let p = Day.utc.dateComponents([.year, .month, .day], from: utcDate)
        self.init(p.year!, p.month!, p.day!)
    }
    private var utcDate: Date { Day.utc.date(from: DateComponents(year: y, month: m, day: d))! }
    var description: String { String(format: "%04d-%02d-%02d", y, m, d) }
    func adding(days n: Int) -> Day { Day(utcDate: Day.utc.date(byAdding: .day, value: n, to: utcDate)!) }
    func adding(months n: Int) -> Day { Day(utcDate: Day.utc.date(byAdding: .month, value: n, to: utcDate)!) }
    func days(since o: Day) -> Int { Day.utc.dateComponents([.day], from: o.utcDate, to: utcDate).day! }
    /// 0 = Monday … 6 = Sunday
    var weekdayIndex: Int { (Day.utc.component(.weekday, from: utcDate) + 5) % 7 }
    static let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    static let longNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    var weekday: String { Day.names[weekdayIndex] }
    var long: String { "\(Day.longNames[weekdayIndex]) \(d) \(Day.months[m - 1]) \(y)" }
    var medium: String { "\(weekday) \(d) \(Day.months[m - 1].prefix(3)) \(y)" }
    var short: String { "\(d) \(Day.months[m - 1].prefix(3)) \(y)" }
    /// Start of this day in the Mac's own time zone.
    var localStart: Date { Calendar.current.startOfDay(for: Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!) }
    static func < (a: Day, b: Day) -> Bool { (a.y, a.m, a.d) < (b.y, b.m, b.d) }
    init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let v = Day(s) else { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "bad day \(s)")) }
        self = v
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(description) }
}

// MARK: - Plan data (plan.json, checked against the PDF by stage-3/check75.py)

struct Plan: Decodable {
    struct Workout: Decodable {
        let label: String, gym: String?, cardio: String?, weekday: String?, longRun: Bool
        enum CodingKeys: String, CodingKey { case label, gym, cardio, weekday, longRun = "long_run" }
        /// The 5-min cooldown comes after gym with a walk or run, and after MMA.
        var cooldown: Bool { gym != nil && cardio != nil }
    }
    struct Week: Decodable {
        let week: Int, stage: Int, appWeek: String, workouts: [Workout]
        enum CodingKeys: String, CodingKey { case week, stage, appWeek = "app_week", workouts }
    }
    struct Exercise: Decodable { let name: String, sets: String, note: String? }
    struct Block: Decodable { let title: String?, note: String?, items: [Exercise] }
    struct Session: Decodable { let subtitle: String?, warmup: Block?, workout: Block?, cooldown: Block?, push: [Exercise]?, pull: [Exercise]?, howTo: [String]?
        enum CodingKeys: String, CodingKey { case subtitle, warmup, workout, cooldown, push, pull, howTo = "how_to" } }
    struct Meals: Decodable {
        let snack: String, lunch: [String], dinner: [String], kcal: String, protein: String
        enum CodingKeys: String, CodingKey { case snack, lunch, dinner, kcal = "kcal_weeks_1_19", protein = "protein_weeks_1_19" }
    }
    struct Diet: Decodable {
        let menu: [String: Meals], everyDay: [String: String], addOns: [String: String]
        let oneExtra: String, dailyAverage: String, times: [String: [String]], notes: [String]
        enum CodingKeys: String, CodingKey { case menu, everyDay = "every_day", addOns = "add_ons", oneExtra = "one_extra", dailyAverage = "daily_average", times, notes }
    }
    struct Care: Decodable {
        let daily: [String: [String]], weekly: [String], monthly: [String], yearly: [String], yearlyNote: String, always: [String]
        enum CodingKeys: String, CodingKey { case daily, weekly = "weekly_sunday", monthly = "monthly_occasional", yearly = "yearly_first_time_now", yearlyNote = "yearly_note", always }
    }
    struct Treadmill: Decodable { let time: String, incline: String, speed: String, note: String
        enum CodingKeys: String, CodingKey { case time = "Time", incline = "Incline", speed = "Speed", note } }
    /// One day of a running app. Every run also has a 5 min warm-up and a 5 min cool-down.
    struct Run: Decodable {
        struct Part: Decodable { let min: Double, kind: String }
        struct Step: Decodable { let times: Int, parts: [Part] }
        let day: String, steps: [Step], note: String?
        var minutes: Double { 10 + steps.reduce(0) { $0 + Double($1.times) * $1.parts.reduce(0) { $0 + $1.min } } }
        static func text(_ n: Double) -> String { n == n.rounded() ? "\(Int(n))" : "\(n)" }
        /// "20 min run, 6 × (3 min faster run + 2 min run), 20 min run"
        var line: String {
            steps.map { s in
                let p = s.parts.map { "\(Run.text($0.min)) min \($0.kind)" }.joined(separator: " + ")
                return s.times == 1 ? p : "\(s.times) × (\(p))"
            }.joined(separator: ", ")
        }
    }
    /// What each day of the running apps holds, by app week such as "10K W1". Empty when runs.json is not there.
    var runs: [String: [Run]] = [:]
    func run(_ appWeek: String, _ day: String) -> Run? { runs[appWeek]?.first { $0.day == day } }
    static func loadRuns(_ url: URL) throws -> [String: [Run]] { try JSONDecoder().decode([String: [Run]].self, from: Data(contentsOf: url)) }
    let weeks: [Week], sessions: [String: Session], starNote: String, treadmill: Treadmill, diet: Diet, care: Care
    /// Names of the workouts in the plan before this one, by "week.position". Only used to show what was ticked back then.
    let oldLabels: [String: String]
    enum CodingKeys: String, CodingKey { case weeks, sessions, starNote = "star_note", treadmill, diet, care, oldLabels = "old_labels" }

    /// The gym sessions of each stage, for the Gym tab.
    static let stages: [(title: String, weeks: ClosedRange<Int>, sessions: [String])] = [
        ("Week 1 · Treadmill", 1...1, ["Novice 0"]), ("Weeks 2–9 · 10K", 2...9, ["Novice 0"]), ("Weeks 10–19 · 10K", 10...19, ["Beginner 1", "Beginner 2", "Beginner 3"]),
        ("Weeks 20–47 · 21K, then 42K", 20...47, ["Novice 1 A", "Novice 1 B", "Intermediate 1", "Intermediate 2"]), ("From week 48 · 42K", 48...75, ["Novice 2 A", "Novice 2 B", "Advanced 1", "Advanced 2"])]
    /// Care, meals and the journal follow the calendar from this day on, with no end.
    static let begins = Day(2026, 12, 30)
    var totalWorkouts: Int { weeks.reduce(0) { $0 + $1.workouts.count } }
    static func load(_ url: URL) throws -> Plan { try JSONDecoder().decode(Plan.self, from: Data(contentsOf: url)) }
}

// MARK: - One day's checklist

struct Item: Codable, Equatable, Identifiable {
    var id: String, title: String
    var note: String?
    var week: Int?, index: Int?  // set for a workout
    var details: [DetailGroup]?  // shown when the name is clicked
    var isWorkout: Bool { week != nil && !isOld }
    /// A workout of the plan before this one, in a list saved back then. It can be seen but not changed.
    var isOld: Bool { id.hasPrefix("workout.") }
    var isDue: Bool { id.hasPrefix("due.") }
}
struct Menu: Equatable { let snack, lunch, dinner, also, total: String }

/// Calories and protein count as one: calories not above the day's total, and protein within 20% of it. Blank or unreadable is not done.
struct Diet: Equatable {
    let kcal: Int, protein: Int
    var least: Int { Int((Double(protein) * 0.8).rounded(.up)) }
    var most: Int { Int((Double(protein) * 1.2).rounded(.down)) }
    var total: String { "\(DayBuilder.thousands(kcal)) kcal, \(protein) g protein" }
    var text: String { "\(DayBuilder.thousands(kcal)) kcal or less, \(least)–\(most) g protein" }
    func done(calories: String, protein p: String) -> Bool {
        guard let k = Diet.read(calories, "kcal"), let g = Diet.read(p, "g") else { return false }
        return k <= Double(kcal) && g >= Double(protein) * 0.8 && g <= Double(protein) * 1.2
    }
    /// 1900, 1,900, 1900 kcal or 600+700+500.
    static func read(_ t: String, _ unit: String) -> Double? {
        var s = t.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.hasSuffix(unit) { s = String(s.dropLast(unit.count)) }
        return Amount.parse(s)
    }
}

struct DayBuilder {
    let plan: Plan
    /// Days on which each due task was ticked.
    var dueDone: [String: Set<Day>] = [:]
    /// "week.position" of each ticked workout, with the day it was ticked.
    var workoutDone: [String: Day] = [:]
    /// Days on which MMA was ticked.
    var mmaDone: Set<Day> = []
    /// Items started early with "Start now".
    var early: [String: Day] = [:]
    /// The week jumped to, from that day on.
    var jump: (week: Int, since: Day)?
    /// "Do another today" was pressed on this day, when this many were done.
    var another: (day: Day, after: Int)?

    func unlocked(_ id: String, on day: Day) -> Bool {
        guard let u = Unlock.all.first(where: { $0.id == id }) else { return true }
        return day >= min(u.date, early[id] ?? u.date)
    }
    func comingUp(on day: Day) -> [Unlock] {
        return Unlock.all.filter { u in early[u.id].map { $0 > day } ?? (u.firstShown > day) }.sorted { $0.firstShown < $1.firstShown }
    }

    func dueTasks(on day: Day) -> [DueTask] {
        let m = plan.care.monthly
        var firsts: [Day] = [], sundays: [Day] = [], d = Day(2026, 12, 1)
        while d <= day {
            if d >= Plan.begins { firsts.append(d) }
            let s = d.adding(days: 6 - d.weekdayIndex)
            if s >= Plan.begins { sundays.append(s) }
            d = d.adding(months: 1)
        }
        let trim = ["Haircut", "Beard trim + clean neck and cheek lines"] + (unlocked("brows", on: day) ? ["Eyebrows, nose + ear hair"] : [])
        return [
            DueTask(id: "due.body", title: "Full body check", dates: [Plan.begins], details: [
                DetailGroup(title: "", lines: plan.care.yearly + ["Skin check: ringworm, ingrown hairs, ear swelling"]), DetailGroup(title: "From the plan", lines: [plan.care.yearlyNote])]),
            DueTask(id: "due.trim", title: "Beard + hair trim", dates: firsts, details: [DetailGroup(title: "", lines: trim)]),
            DueTask(id: "due.photos", title: m[1], dates: firsts, details: []),
            DueTask(id: "due.shoes", title: m[2], dates: firsts, details: []),
            DueTask(id: "due.mouthguard", title: m[4], dates: firsts.filter { $0.m % 3 == 1 }, details: []),
            DueTask(id: "due.dentist", title: m[6], dates: firsts.filter { $0.m % 6 == 1 }, details: []),
            DueTask(id: "due.clothes", title: m[5], dates: [Day(2027, 4, 5), Day(2027, 10, 11), Day(2028, 4, 23)], details: []),
            DueTask(id: "due.bedsheet", title: "Change bedsheet + pillowcase", dates: sundays, details: [])]
    }
    /// Appears on its date, stays until ticked, and stays visible as done for the rest of that day.
    func isDue(_ t: DueTask, on day: Day) -> Bool {
        guard let latest = t.dates.filter({ $0 <= day }).max() else { return false }
        return (dueDone[t.id] ?? []).filter { $0 < day }.max().map { $0 < latest } ?? true
    }

    // MARK: training, which follows the ticks and never the calendar

    typealias Slot = (week: Int, index: Int, workout: Plan.Workout)
    var slots: [Slot] { plan.weeks.flatMap { w in w.workouts.enumerated().map { (w.week, $0.offset, $0.element) } } }
    static func id(_ s: Slot) -> String { "\(s.week).\(s.index)" }
    /// The next unticked workout as it stood at the end of `day`. After a jump, the search starts at that week and then goes back for anything left.
    func next(on day: Day) -> Slot? {
        let open = slots.filter { s in workoutDone[DayBuilder.id(s)].map { $0 > day } ?? true }
        if let j = jump, day >= j.since, let s = open.first(where: { $0.week >= j.week }) { return s }
        return open.first
    }
    func done(on day: Day) -> [Slot] { slots.filter { workoutDone[DayBuilder.id($0)] == day } }
    /// One a day: those ticked that day, or the next one, which waits as long as it needs to.
    func workouts(on day: Day) -> [Slot] {
        let d = done(on: day), more = d.isEmpty || another.map { $0.day == day && $0.after == d.count } ?? false
        return more ? d + (next(on: day).map { [$0] } ?? []) : d
    }
    /// The plan week is the week of the next workout. Nil when every workout is done.
    func planWeek(on day: Day) -> Plan.Week? { next(on: day).map { plan.weeks[$0.week - 1] } }
    /// Weeks 2 to 19 suggest Mon, Wed and Fri. Every other week is fine on any day.
    static func suggested(_ s: Slot, on day: Day) -> Bool { !(2...19).contains(s.week) || ["Mon", "Wed", "Fri"].contains(day.weekday) }
    func mmaSuggested(on day: Day) -> Bool { ["Tue", "Thu", "Sat"].contains(day.weekday) && (workouts(on: day).first?.week ?? 99) <= 19 }
    func header(_ day: Day) -> String {
        guard day >= Plan.begins else { return "" }
        return planWeek(on: day).map { "Week \($0.week) · \($0.appWeek)" } ?? "All workouts done"
    }

    func skinCare(_ day: Day) -> [DetailGroup] {
        let sunday = day.weekday == "Sun", mma = mmaDone.contains(day) || mmaSuggested(on: day)
        let nights = day < Day(2027, 1, 25) ? ["Mon", "Fri"] : ["Mon", "Wed", "Fri"]
        var morning = ["Cleanser", "Moisturizer", plan.care.daily["Morning"]![1], plan.care.daily["Morning"]![2]]
        if unlocked("vitaminC", on: day) { morning.insert("Vitamin C serum", at: 1) }
        var shower = ["Normal moisturizer on forearm + buttock patches"]
        if unlocked("bodywash", on: day), mma || sunday { shower.insert("AHA-BHA body wash on chest and back", at: 0) }
        var night = ["Cleanser"]
        if unlocked("exfoliation", on: day), sunday { night.append("Face exfoliation") }
        if unlocked("retinoid", on: day), nights.contains(day.weekday) { night.append("Retinoid") }
        night.append("Moisturizer on face, neck and under eyes")
        if unlocked("handsFeet", on: day) { night.append("Moisturizer on hands + feet") }
        return [DetailGroup(title: "Morning", lines: morning), DetailGroup(title: "After shower", lines: shower), DetailGroup(title: "Night", lines: night)]
    }

    func build(_ day: Day) -> [Item] {
        guard day >= Plan.begins else { return [] }
        var out = [Item(id: "sleep", title: "7–8 hrs sleep", note: "Last night"), Item(id: "skincare", title: "SkinCare", details: skinCare(day)), Item(id: "reading", title: "Reading")]
        let gym = workouts(on: day).map { x -> Item in
            let wait = workoutDone[DayBuilder.id(x)] != day && !DayBuilder.suggested(x, on: day)
            return Item(id: "gym." + DayBuilder.id(x), title: x.workout.label, note: wait ? "Suggested " + nextSuggested(after: day) : nil, week: x.week, index: x.index)
        }
        let mma = mmaSuggested(on: day)
        out += mma ? [Item(id: "mma", title: "MMA", note: "Suggested")] + gym : gym + [Item(id: "mma", title: "MMA")]
        if ["Tue", "Thu", "Sat", "Sun"].contains(day.weekday) { out.append(Item(id: "hair", title: "Shampoo + conditioner")) }
        if day.weekday == "Sun" {
            out += [Item(id: "sun.nails", title: "Nails"), Item(id: "sun.towels", title: "Wash towels"),
                    Item(id: "sun.gear", title: "Clean MMA gear", details: [DetailGroup(title: "", lines: [plan.care.daily["After training"]![4], plan.care.weekly[6]])])]
            if unlocked("shoes", on: day) { out.append(Item(id: "sun.shoes", title: plan.care.weekly[7])) }
            if (planWeek(on: day)?.week ?? 99) >= 44 { out.append(Item(id: "sun.chest", title: "Trim chest, stomach, armpits")) }
        }
        out += dueTasks(on: day).filter { isDue($0, on: day) }.map { Item(id: $0.id, title: $0.title, details: $0.details.isEmpty ? nil : $0.details) }
        return DayBuilder.withCooldown(out, mma: mmaDone.contains(day))
    }
    /// The cooldown box follows a ticked MMA box. A gym + cardio workout already includes its own.
    static func withCooldown(_ items: [Item], mma: Bool) -> [Item] {
        var out = items.filter { $0.id != "cooldown" || $0.note != "After MMA" }
        if mma, !out.contains(where: { $0.id == "cooldown" }), let i = out.firstIndex(where: { $0.id == "mma" }) { out.insert(Item(id: "cooldown", title: Cooldown.title, note: "After MMA", details: Cooldown.details), at: i + 1) }
        return out
    }
    private func nextSuggested(after day: Day) -> String { (1...7).map { day.adding(days: $0) }.first { ["Mon", "Wed", "Fri"].contains($0.weekday) }!.weekday }

    /// Tomorrow's food. Its training is the next workout still open after today's ticks.
    /// The PDF gives day totals for weeks 1–19, with MMA on Tue, Thu and Sat. Later ones are worked out from them, so they say "about".
    static let extra = (kcal: 100, protein: 2), milkAndExtra = (kcal: 250, protein: 10)
    func tomorrowsMenu(on day: Day) -> Menu? {
        let t = day.adding(days: 1)
        guard t >= Plan.begins, let m = plan.diet.menu[t.weekday] else { return nil }
        let x = next(on: t), week = x?.week ?? plan.weeks.count, mma = mmaSuggested(on: t)
        var also = "Shake, milk and fruit"
        if week >= 48 { also += ", plus 1 more glass of milk and 1 more extra" }
        also += mma ? ", plus 1 extra before MMA" : ". If you do MMA, 1 extra before it"
        if let x, x.workout.longRun { also += ". If you do \(x.workout.label), 2 extras: one before, one after" }
        let join = { (l: [String]) in l.joined(separator: ", ").replacingOccurrences(of: ":,", with: ":") }
        return Menu(snack: m.snack, lunch: join(m.lunch), dinner: join(m.dinner), also: also, total: total(t.weekday, week: week, mma: mma, longRun: false) + (x?.workout.longRun == true ? ". With \(x!.workout.label): " + total(t.weekday, week: week, mma: mma, longRun: true) : ""))
    }
    func total(_ weekday: String, week: Int, mma: Bool, longRun: Bool) -> String {
        let m = plan.diet.menu[weekday]!
        if week <= 19, mma == ["Tue", "Thu", "Sat"].contains(weekday), !longRun { return "\(m.kcal), \(m.protein)" }
        let t = amounts(weekday, week: week, mma: mma, longRun: longRun)
        return "about \(DayBuilder.thousands(t.kcal)) kcal, \(t.protein) g protein"
    }
    static func thousands(_ k: Int) -> String { k < 1000 ? "\(k)" : "\(k / 1000),\(String(format: "%03d", k % 1000))" }
    func amounts(_ weekday: String, week: Int, mma: Bool, longRun: Bool) -> (kcal: Int, protein: Int) {
        let m = plan.diet.menu[weekday]!, usual = ["Tue", "Thu", "Sat"].contains(weekday)
        let number = { (s: String) in Int(s.filter(\.isNumber))! }, extras = (mma ? 1 : 0) - (usual ? 1 : 0) + (longRun ? 2 : 0)
        let k = number(m.kcal) + extras * DayBuilder.extra.kcal + (week >= 48 ? DayBuilder.milkAndExtra.kcal : 0)
        let p = number(m.protein) + extras * DayBuilder.extra.protein + (week >= 48 ? DayBuilder.milkAndExtra.protein : 0)
        return (k, p)
    }
    /// What a day's food adds up to: the same numbers as its menu. The extras for a long run count once it is ticked, and those for MMA when it is suggested or ticked.
    func diet(on day: Day) -> Diet {
        let done = done(on: day), t = amounts(day.weekday, week: workouts(on: day).first?.week ?? plan.weeks.count, mma: mmaDone.contains(day) || mmaSuggested(on: day), longRun: done.contains { $0.workout.longRun })
        return Diet(kcal: t.kcal, protein: t.protein)
    }
}
