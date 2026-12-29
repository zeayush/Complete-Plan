import Foundation

/// The five symbols in each day of the Summary.
enum Habit: Int, CaseIterable, Identifiable {
    case sleep, skincare, reading, training, other
    var id: Int { rawValue }
    var name: String { ["Sleep", "SkinCare", "Reading", "Training", "Everything else"][rawValue] }
    var icon: String { ["moon.fill", "drop.fill", "book.fill", "dumbbell.fill", "checklist"][rawValue] }
}
struct Count: Equatable {
    var done = 0, total = 0
    var share: Double { total == 0 ? 0 : Double(done) / Double(total) }
    static func + (a: Count, b: Count) -> Count { Count(done: a.done + b.done, total: a.total + b.total) }
}
typealias DayTally = [Habit: Count]

enum Tally {
    /// What a day counts for. A habit with nothing planned is left out.
    /// - Training waits for you, so it only counts when done and is never a miss. `trained` is how many workouts were ticked that day.
    /// - `boxes` is Work, Content, Creative and Diet.
    /// - Tasks that wait until ticked, such as the dentist, also count only when ticked.
    static func day(items: [Item], ticks: Set<String>, trained: Int, boxes: Count = Count(), due: (String) -> Bool) -> DayTally {
        var t = DayTally(), sessions = trained
        func add(_ h: Habit, _ done: Bool) { t[h] = (t[h] ?? Count()) + Count(done: done ? 1 : 0, total: 1) }
        if ticks.contains("mma") { sessions += 1 }
        for _ in 0..<sessions { add(.training, true) }
        for i in items where !i.isWorkout && !i.isOld && i.id != "mma" {
            let done = i.isDue ? due(i.id) : ticks.contains(i.id)
            switch i.id {
            case "sleep": add(.sleep, done)
            case "skincare": add(.skincare, done)
            case "reading": add(.reading, done)
            case "cooldown": if sessions > 0 || done { add(.other, done) }
            default: if !i.isDue || done { add(.other, done) }
            }
        }
        if boxes.total > 0 { t[.other] = (t[.other] ?? Count()) + boxes }
        return t
    }
    /// The daily habits only. Training has no misses, so it would always look perfect.
    static let habits: [Habit] = [.sleep, .skincare, .reading, .other]
    static func total(_ days: [DayTally]) -> Count { days.flatMap { d in habits.compactMap { d[$0] } }.reduce(Count(), +) }
    /// Strongest and weakest habit. Nil until there are three days, or when there is no real difference to point at.
    static func bestAndWorst(_ days: [DayTally]) -> (best: (Habit, Count)?, worst: (Habit, Count)?) {
        guard days.count >= 3 else { return (nil, nil) }
        let all = habits.compactMap { h -> (Habit, Count)? in let c = days.compactMap { $0[h] }.reduce(Count(), +); return c.total > 0 ? (h, c) : nil }
        let best = all.max { $0.1.share < $1.1.share }, worst = all.min { $0.1.share < $1.1.share }
        return (best.flatMap { $0.1.done > 0 ? $0 : nil }, worst.flatMap { $0.1.share < 1 && $0.0 != best?.0 ? $0 : nil })
    }
}
