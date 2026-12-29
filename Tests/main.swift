import Foundation
// Usage: tests <plan.json> <proposed_days_v2.json> <scratch dir>
let a = CommandLine.arguments
let plan = try Plan.load(URL(fileURLWithPath: a[1]))
var failed = 0, passed = 0
func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { passed += 1; print("PASS", name) } else { failed += 1; print("FAIL", name, "|", detail()) }
}
let base = ["7–8 hrs sleep", "SkinCare", "Reading"], sh = "Shampoo + conditioner", sun = ["Nails", "Wash towels", "Clean MMA gear"], m = plan.care.monthly
let d0 = Plan.begins, today = Day(2026, 12, 30), firstMonday = Day(2026, 12, 28)
func key(_ s: DayBuilder.Slot?) -> String { s.map(DayBuilder.id) ?? "-" }
/// One plan week finished in each real week, all care done the day before.
func reach(_ week: Int) -> (DayBuilder, Day) {
    var b = DayBuilder(plan: plan); let mon = firstMonday.adding(days: 7 * (week - 1))
    for w in plan.weeks where w.week < week { for i in w.workouts.indices { b.workoutDone["\(w.week).\(i)"] = firstMonday.adding(days: 7 * (w.week - 1) + (w.week == 1 ? i + 1 : i * 2)) } }
    for t in b.dueTasks(on: mon) { b.dueDone[t.id] = [mon.adding(days: -1)] }
    return (b, mon)
}
func titles(_ b: DayBuilder, _ d: Day) -> [String] { b.build(d).map(\.title) }
func item(_ b: DayBuilder, _ d: Day, _ id: String) -> Item? { b.build(d).first { $0.id == id } }

// the plan
let per = plan.weeks.map(\.workouts.count), sum = { (r: ClosedRange<Int>) in per[(r.lowerBound - 1)...(r.upperBound - 1)].reduce(0, +) }
let blocks: [Int] = [sum(1...1), sum(2...9), sum(10...19), sum(20...47), sum(48...75)], wanted: [Int] = [4, 24, 30, 86, 99]
check("75 weeks numbered in order, 243 workouts in blocks of 4, 24, 30, 86, 99", plan.weeks.map(\.week) == Array(1...75) && blocks == wanted && plan.totalWorkouts == 243)
check("Every workout opens to exercises or a run, and only gym + cardio has the cooldown", plan.weeks.allSatisfy { $0.workouts.allSatisfy { x in (x.gym.map { plan.sessions[$0] != nil } ?? (x.cardio != nil)) && x.cooldown == (x.gym != nil && x.cardio != nil) } })
check("Gym tab: every week is in one stage, and each stage lists exactly the sessions its weeks use", Plan.stages.flatMap { Array($0.weeks) } == Array(1...75) && Plan.stages.allSatisfy { s in Set(s.weeks.flatMap { plan.weeks[$0 - 1].workouts.compactMap(\.gym) }) == Set(s.sessions) } && Set(Plan.stages.flatMap(\.sessions)) == Set(plan.sessions.keys))
check("Novice 0 has 3 push, 3 pull and 4 tips; week 1 has treadmill settings", plan.sessions["Novice 0"]?.push?.count == 3 && plan.sessions["Novice 0"]?.pull?.count == 3 && plan.sessions["Novice 0"]?.howTo?.count == 4 && plan.treadmill.incline == "3–5%")
check("Cooldown: 7 stretches, knees to chest right after the lying hamstring stretch", Cooldown.steps.count == 7 && Cooldown.steps[3].0 == "Lying hamstring stretch" && Cooldown.steps[4] == ("Knees to chest, lying on your back", "30s"))
check("The separate 4-minute stretch is gone", plan.sessions.values.allSatisfy { $0.cooldown == nil })
// the days in the brief
var z = DayBuilder(plan: plan)
check("29 Dec is blank: no list, no week", titles(z, Day(2026, 12, 29)).isEmpty && z.header(Day(2026, 12, 29)).isEmpty)
check("Day 1, 30 Dec: first walk, MMA below it", titles(z, today) == base + ["Treadmill walk 1 + Novice 0", "MMA", "Full body check"] && item(z, today, "mma")?.note == nil && item(z, today, "gym.1.0")?.note == nil, "\(titles(z, today))")
for (w, label) in [(2, "D1 + Novice 0"), (3, "D2 + Novice 0"), (10, "D1 + Beginner 1"), (20, "D1"), (21, "Novice 1 B"), (44, "D1 + Novice 1 B"), (48, "D1 + Novice 2 B")] {
    let (b, d) = reach(w), extra = w == 10 ? ["Beard + hair trim", m[1], m[2]] : []
    check("First workout of week \(w): \(label)", titles(b, d) == base + [label, "MMA"] + extra && b.header(d).hasPrefix("Week \(w) · "), "\(b.header(d)) \(titles(b, d))")
}
// training follows the ticks
func work(_ b: DayBuilder, _ d: Day) -> [String] { b.workouts(on: d).map(DayBuilder.id) }
let (w3, mon3) = reach(3)
check("Nothing done for 10 days in week 3: the same workout waits, still week 3", (0...10).allSatisfy { work(w3, mon3.adding(days: $0)) == ["3.0"] && w3.header(mon3.adding(days: $0)).hasPrefix("Week 3 ") })
check("It waits for 1,500 days too, with no end date", (0..<1500).allSatisfy { work(w3, mon3.adding(days: $0)) == ["3.0"] && !w3.build(mon3.adding(days: $0)).isEmpty })
var s = DayBuilder(plan: plan); s.workoutDone["1.0"] = today
check("Ticked: today keeps only that one, tomorrow shows the next", work(s, today) == ["1.0"] && work(s, today.adding(days: 1)) == ["1.1"])
s.another = (today, 1)
check("Do another today adds one, for today only", work(s, today) == ["1.0", "1.1"] && work(s, today.adding(days: 1)) == ["1.1"])
s.workoutDone["1.1"] = today
check("After that one is ticked, no third appears by itself", work(s, today) == ["1.0", "1.1"] && work(s, today.adding(days: 1)) == ["1.2"])
s = DayBuilder(plan: plan); s.workoutDone["1.0"] = today; s.workoutDone["1.0"] = nil
check("Unticking brings it back", work(s, today) == ["1.0"])
s.jump = (30, today)
check("Jump to week 30, from today on only", work(s, today) == ["30.0"] && s.header(today).hasPrefix("Week 30") && work(s, today.adding(days: -1)) == ["1.0"])
for w in plan.weeks where w.week >= 30 { for i in w.workouts.indices { s.workoutDone["\(w.week).\(i)"] = today.adding(days: 1) } }
check("After a jump, what was skipped still comes back at the end", work(s, today.adding(days: 2)) == ["1.0"])
s = DayBuilder(plan: plan); var day = today, order: [String] = []
while let x = s.next(on: day) { s.workoutDone[key(x)] = day; order.append(key(x)); day = day.adding(days: order.count % 4 + 1) }
check("One a day, with gaps, walks all 243 in order", order == s.slots.map(DayBuilder.id) && order.count == 243)
check("After the last one: all done, and care and meals carry on", s.header(day) == "All workouts done" && titles(s, day).starts(with: base + ["MMA"]) && s.tomorrowsMenu(on: day) != nil)
check("Weeks 2–19 suggest Mon/Wed/Fri; week 1 and week 20 on never do", item(w3, mon3.adding(days: 1), "gym.3.0")?.note == "Suggested Wed" && item(w3, mon3.adding(days: 5), "gym.3.0")?.note == "Suggested Mon" && item(w3, mon3, "gym.3.0")?.note == nil && (0..<7).allSatisfy { n in let (b, d) = reach(20); return item(b, d.adding(days: n), "gym.20.0")?.note == nil })
// MMA
check("MMA box every day; suggested Tue/Thu/Sat only in weeks 1–19", (0..<7).allSatisfy { n in let (b, d) = reach(19), (c, e) = reach(20); let x = d.adding(days: n), y = e.adding(days: n); return item(b, x, "mma")?.note == ([1, 3, 5].contains(n) ? "Suggested" : nil) && item(b, x, "mma") != nil && item(c, y, "mma") != nil && item(c, y, "mma")?.note == nil })
var f = w3; f.mmaDone = [mon3.adding(days: 2)]
check("MMA ticked: its cooldown appears under it, and the workout stays next", { let t = titles(f, mon3.adding(days: 2)); return t.firstIndex(of: "MMA").map { t[$0 + 1] == "5-min cooldown" } ?? false }() && work(f, mon3.adding(days: 3)) == ["3.0"] && !titles(w3, mon3.adding(days: 2)).contains("5-min cooldown"))
check("Changing MMA on a saved past list adds and removes only that cooldown", DayBuilder.withCooldown(DayBuilder.withCooldown(w3.build(mon3), mma: true), mma: false) == w3.build(mon3))
// tied to the plan week
func also(_ b: DayBuilder, _ d: Day) -> String { b.tomorrowsMenu(on: d)!.also }
let (w47, e47) = reach(47), (w48, e48) = reach(48), (w20, e20) = reach(20), (w19, e19) = reach(19)
check("Daily extras start in week 48, not 47", !also(w47, e47).contains("more glass") && also(w48, e48).contains("1 more glass of milk and 1 more extra"))
check("Long run extras start with the 21K app", { var b = w20; for i in 0...1 { b.workoutDone["20.\(i)"] = e20 }; return also(b, e20).contains("2 extras") }() && !plan.weeks.prefix(19).contains { $0.workouts.contains(where: \.longRun) })
check("Long runs: the last run of each 21K week, and every run without gym in 42K", plan.weeks.allSatisfy { w in w.appWeek.hasPrefix("21K") ? w.workouts.lastIndex { $0.cardio != nil } == w.workouts.firstIndex(where: \.longRun) : w.workouts.allSatisfy { $0.longRun == (w.appWeek.hasPrefix("42K") && $0.cardio != nil && $0.gym == nil) } })
let sunday = { (w: Int) -> [String] in let (b, d) = reach(w); return titles(b, d.adding(days: 6)) }
check("Chest trim: hidden before week 44, then Sundays only", !sunday(43).contains("Trim chest, stomach, armpits") && sunday(44).contains("Trim chest, stomach, armpits") && !titles(reach(44).0, reach(44).1).contains("Trim chest, stomach, armpits") && !w3.build(Day(2028, 1, 2)).map(\.title).contains("Trim chest, stomach, armpits"))
check("Meals follow the real date, whatever the plan week", (0..<7).allSatisfy { n in let d = mon3.adding(days: n); return w3.tomorrowsMenu(on: d)!.snack == plan.diet.menu[d.adding(days: 1).weekday]!.snack && w48.tomorrowsMenu(on: d)!.dinner == w3.tomorrowsMenu(on: d)!.dinner })
check("Weeks 1–19 show the PDF's own totals, every day", (0..<7).allSatisfy { n in let d = e19.adding(days: n), x = plan.diet.menu[d.adding(days: 1).weekday]!; return w19.tomorrowsMenu(on: d)!.total == "\(x.kcal), \(x.protein)" })
let table = ["Mon": (1910, 160), "Tue": (1920, 176), "Wed": (1910, 162), "Thu": (1940, 162), "Fri": (1980, 159), "Sat": (1900, 162), "Sun": (1960, 161)]
let kcal = { (k: Int, p: Int) in "about \(k / 1000),\(String(format: "%03d", k % 1000)) kcal, \(p) g protein" }
check("Later totals match the table you approved", table.allSatisfy { d, v in z.total(d, week: 20, mma: false, longRun: false) == kcal(v.0, v.1) && z.total(d, week: 48, mma: false, longRun: false) == kcal(v.0 + 250, v.1 + 10) && z.total(d, week: 30, mma: true, longRun: false) == kcal(v.0 + 100, v.1 + 2) && z.total(d, week: 60, mma: false, longRun: true) == kcal(v.0 + 450, v.1 + 14) })
// care
// SkinCare contents against the independent stage-2 script
let g = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: a[2]))) as! [[String: Any]]
let norm = { (s: String) in s.lowercased() }
for x in g where !(x["day"] as! String).hasSuffix("12-29") {
    let d = Day(x["day"] as! String)!, sec = (x["sections"] as! [[Any]]).first { $0[0] as! String == "SkinCare" }![1] as! [[Any]]
    let want = sec.map { ($0[1] as! [String]).map(norm) }, got = DayBuilder(plan: plan).skinCare(d).map { $0.lines.map(norm) }
    check("SkinCare contents \(d.medium)", want == got, "\n app  \(got)\n want \(want)")
}
// every day for four years
var d = d0, bad: [String] = []; let banned = ["anti-chafe", "urea", "antifungal", "coconut", "pull-apart", "foam", "pumice", "massage", "tongue", "perfume", "sunglasses", "monitor", "stand up", "screens", "roti", "shake", "eggs", "curd", "late", "missed", "behind", "of 75"]
for n in 0..<1460 {
    for b in [z, w48] {
        let i = b.build(d), text = (b.header(d) + " " + i.map { $0.title + " " + ($0.note ?? "") }.joined(separator: " ")).lowercased(), skin = b.skinCare(d).flatMap(\.lines), words = Set(text.split { !$0.isLetter }.map(String.init))
        if Set(i.map(\.id)).count != i.count { bad.append("\(d) repeated item") }
        for x in banned where x == "late" ? words.contains(x) : text.contains(x) { bad.append("\(d) contains \(x)") }
        if i.contains(where: { $0.id == "sun.gear" }) != (d.weekday == "Sun") { bad.append("\(d) gear") }
        if skin.contains("Retinoid") != (d >= Day(2027, 1, 11) && (["Mon", "Fri"].contains(d.weekday) || d.weekday == "Wed" && d >= Day(2027, 1, 25))) { bad.append("\(d) retinoid") }
        if skin.contains("Face exfoliation") != (d.weekday == "Sun" && d >= Day(2027, 4, 11)) { bad.append("\(d) exfoliation") }
        if b.tomorrowsMenu(on: d) == nil { bad.append("\(d) menu") }
    }
    d = d.adding(days: 1); _ = n
}
check("1,460 days: right items, nothing removed slips in, never late, missed or behind", bad.isEmpty, "\(bad.count): \(bad.prefix(5))")
func shown(_ b: DayBuilder, _ d: Day) -> [String] { b.build(d).map(\.id) }
var u = DayBuilder(plan: plan)
check("Monthly tasks wait for the 1st and stay until ticked", !shown(u, Day(2026, 12, 31)).contains("due.trim") && shown(u, Day(2027, 1, 1)).contains("due.trim") && shown(u, Day(2027, 1, 2)).contains("due.trim"))
u.dueDone["due.trim"] = [Day(2027, 1, 2)]
check("Ticked monthly task is gone next day, back on 1 Feb", shown(u, Day(2027, 1, 2)).contains("due.trim") && !shown(u, Day(2027, 1, 3)).contains("due.trim") && !shown(u, Day(2027, 1, 31)).contains("due.trim") && shown(u, Day(2027, 2, 1)).contains("due.trim"))
u.dueDone["due.body"] = [Day(2026, 12, 30)]
check("Full body check never returns once ticked", (1...900).allSatisfy { !shown(u, Day(2026, 12, 30).adding(days: $0)).contains("due.body") })
check("Care dates unchanged: clothes 5 Apr and 11 Oct 2027 and 23 Apr 2028, bedsheet on the first Sunday", u.dueTasks(on: Day(2027, 3, 1)).first { $0.id == "due.clothes" }!.dates == [Day(2027, 4, 5), Day(2027, 10, 11), Day(2028, 4, 23)] && Array(u.dueTasks(on: Day(2027, 3, 30)).first { $0.id == "due.bedsheet" }!.dates) == [Day(2027, 1, 3), Day(2027, 2, 7), Day(2027, 3, 7)])
let trim = { (d: Day) in u.dueTasks(on: d)[1].details[0].lines.count }
check("Trim list: 2 on 1 Jan, 3 from 1 Feb, chest no longer in it", trim(Day(2027, 1, 1)) == 2 && trim(Day(2027, 2, 1)) == 3 && trim(Day(2027, 10, 1)) == 3)
var e = DayBuilder(plan: plan)
check("Coming up lists 8 on day 1, none at the end", e.comingUp(on: d0).count == 8 && e.comingUp(on: Day(2027, 10, 1)).isEmpty)
e.early["vitaminC"] = d0
check("Start now adds vitamin C today and clears it from Coming up", e.skinCare(d0)[0].lines.contains("Vitamin C serum") && e.comingUp(on: d0).count == 7)
let menu = e.tomorrowsMenu(on: d0)!
check("Tomorrow's menu on 30 Dec", menu == Menu(snack: "30 g roasted chana", lunch: "Chicken tikka rolls: 150 g chicken, 2 rotis, 100 g curd dip", dinner: "Egg curry, 4 eggs, 115 g rice", also: "Shake, milk and fruit, plus 1 extra before MMA", total: "2,040 kcal, 164 g protein"), "\(menu)")
check("Nothing shown before 30 December 2026", (20...29).allSatisfy { e.build(Day(2026, 12, $0)).isEmpty } && !e.build(d0).isEmpty)
// diet: calories and protein as one
let dt = z.diet(on: today)
check("Diet on day 1 uses the menu's own total: 1,910 kcal and 162 g", dt == Diet(kcal: 1910, protein: 162) && dt.total == "1,910 kcal, 162 g protein" && dt.least == 130 && dt.most == 194, dt.text)
let meals: [(String, String, Bool)] = [("1910", "162", true), ("1911", "162", false), ("1,500", "130", true), ("1500", "129", false), ("1500", "194", true), ("1500", "195", false), ("1900 kcal", "150 g", true), ("600+700+500", "50+60+40", true), ("", "162", false), ("1900", "", false), ("", "", false), ("lots", "162", false), (" 1900 ", " 162 ", true)]
check("Diet: over the calories, protein more than 20% off, or blank is not done", meals.allSatisfy { dt.done(calories: $0.0, protein: $0.1) == $0.2 }, "\(meals.filter { dt.done(calories: $0.0, protein: $0.1) != $0.2 })")
check("Diet matches the menu shown the evening before, for 600 days", (0..<600).allSatisfy { n in let d = d0.adding(days: n), t = z.diet(on: d.adding(days: 1)); return z.tomorrowsMenu(on: d)!.total.contains(t.total) })
check("Diet: MMA and a long run raise the day's total only when done", { var b = w20; let d = e20; let plain = b.diet(on: d); b.mmaDone = [d]; let m = b.diet(on: d); b.mmaDone = []; b.workoutDone["20.2"] = d; let l = b.diet(on: d); return m == Diet(kcal: plain.kcal + 100, protein: plain.protein + 2) && l == Diet(kcal: plain.kcal + 200, protein: plain.protein + 4) }())
let sums: [(String, Double?)] = [("450", 450), ("₹1,200", 1200), ("1,20,000", 120000), ("99.50", 99.5), ("200 + 150", 350), ("Rs. 80", 80), ("450/-", 450), ("0", 0), ("lunch", nil), ("200 150", nil), ("50,20", nil), ("-5", nil), ("", nil), ("200+", nil)]
check("Amounts are read exactly or not at all", sums.allSatisfy { Amount.parse($0.0) == $0.1 }, "\(sums.filter { Amount.parse($0.0) != $0.1 })")
check("Amounts are written the Indian way", Amount.text(120000) == "₹1,20,000" && Amount.text(99.5) == "₹99.5" && Amount.text(0) == "₹0")
// summary
func C(_ a: Int, _ b: Int) -> Count { Count(done: a, total: b) }
func tally(_ d: Day, _ ticks: Set<String>, trained: Int = 0, due: Set<String> = []) -> DayTally {
    var b = w3; if ticks.contains("mma") { b.mmaDone = [d] }; return Tally.day(items: b.build(d), ticks: ticks, trained: trained, due: { due.contains($0) })
}
check("Summary: training never counts against you", tally(mon3, []) == [.sleep: C(0, 1), .skincare: C(0, 1), .reading: C(0, 1)] && tally(mon3.adding(days: 1), [])[.training] == nil, "\(tally(mon3, []))")
check("Summary: a workout and MMA each count when done, with MMA's cooldown", tally(mon3, ["mma", "cooldown"], trained: 1)[.training] == C(2, 2) && tally(mon3, ["mma", "cooldown"])[.other] == C(1, 1))
check("Summary: the percentage is for daily habits only", Tally.total([tally(mon3, ["sleep", "mma"], trained: 1)]) == C(1, 4))
let good: DayTally = [.sleep: C(1, 1), .reading: C(0, 1), .training: C(1, 1)], full: DayTally = [.sleep: C(1, 1), .reading: C(1, 1)]
check("Summary: cards wait for three days and stay quiet when nothing is slipping", Tally.bestAndWorst([good, good]).best == nil && Tally.bestAndWorst([good, good, full]).worst?.0 == .reading && Tally.bestAndWorst([good, good, full]).best?.0 == .sleep && Tally.bestAndWorst([full, full, full]).worst == nil)
let boxed = Tally.day(items: w3.build(mon3), ticks: ["sleep", "skincare", "reading"], trained: 0, boxes: C(1, 4), due: { _ in false })
check("Summary: Work, Content, Creative and Diet count as four more", Tally.total([boxed]) == C(4, 7) && boxed[.other] == C(1, 4))
// storage
let dir = URL(fileURLWithPath: a[3]).appendingPathComponent("store-\(getpid())")
do { let s = try Store(directory: dir)
    try s.run("INSERT INTO log VALUES(?,?,?)", ["2026-12-28", "work", "It's “fine” 👍\nनमस्ते"]); try s.run("INSERT INTO ticks VALUES(?,?)", ["2026-12-28", "sleep"]) }
let names = { (w: Int) in plan.weeks[w - 1].workouts.map(\.label) }
check("21K W12 is laid out like 21K W1, with the app's three runs", names(42) == ["D3", "Intermediate 1", "D4 + Novice 1 A"] && names(43) == ["Novice 1 B", "Intermediate 2", "D7"] && names(20) == ["D1", "Intermediate 1", "D3 + Novice 1 A"] && names(21) == ["Novice 1 B", "Intermediate 2", "D6"])
check("42K W16: the extra run is in the second week, and the race is D7", names(74) == ["Novice 2 B", "Advanced 1", "D2"] && names(75) == ["D3", "D4", "Advanced 2", "D7", "Novice 2 A"])

// the runs, when the file from the running apps is there
let runsFile = URL(fileURLWithPath: a[1]).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Shared/runs.json")
if FileManager.default.fileExists(atPath: runsFile.path) {
    var q = plan; q.runs = try Plan.loadRuns(runsFile)
    let all = q.runs.values.flatMap { $0 }.filter { !$0.steps.isEmpty }
    check("Runs: 14 weeks of 10K, 12 of 21K, 16 of 42K, 152 runs", ["10K": 14, "21K": 12, "42K": 16].allSatisfy { k, n in (1...16).filter { q.runs["\(k) W\($0)"] != nil }.count == n } && all.count == 152)
    let missing = plan.weeks.dropFirst().flatMap { w in w.workouts.compactMap(\.cardio).filter { q.run(w.appWeek, $0) == nil }.map { "\(w.appWeek) \($0)" } }
    check("Every run in the plan opens to its steps", missing.isEmpty, "\(missing)")
    check("Every listed day has a run, and only the races have a note", q.runs.values.joined().allSatisfy { !$0.steps.isEmpty } && q.runs.values.joined().filter { $0.note != nil }.count == 2 && q.run("21K W12", "D7")?.note == "Half marathon" && q.run("42K W16", "D7")?.note == "Marathon")
    check("Runs read and add up as in the running app", q.run("10K W1", "D1")?.line == "6 × (1 min run + 1.5 min walk)" && q.run("10K W1", "D1")?.minutes == 25 && q.run("21K W10", "D4")?.minutes == 49.5 && q.run("42K W15", "D2")?.minutes == 72 && q.run("42K W11", "D2")?.minutes == 130)
} else { print("SKIPPED the 4 checks of the runs: Shared/runs.json is not here") }

let s2 = try Store(directory: dir)
check("Boxes and ticks survive closing and reopening the data file", try s2.rows("SELECT value FROM log").first?["value"] == "It's “fine” 👍\nनमस्ते" && s2.rows("SELECT * FROM ticks").count == 1)
let j = try JSONSerialization.jsonObject(with: s2.backup(exportedAt: Date())) as! [String: Any], t = j["tables"] as! [String: [[String: String]]]
check("Backup holds every table and the entries", Set(t.keys) == Set(Store.tables) && t["log"]!.count == 1 && t["ticks"]!.count == 1)
print("\(passed) passed, \(failed) failed"); exit(failed == 0 ? 0 : 1)
