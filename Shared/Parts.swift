import SwiftUI

/// Pieces used by both the Mac and the iPhone app.
extension Color {
    static func pair(_ l: (Double, Double, Double), _ d: (Double, Double, Double)) -> Color {
        #if os(macOS)
        return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(red: d.0, green: d.1, blue: d.2, alpha: 1) : NSColor(red: l.0, green: l.1, blue: l.2, alpha: 1) })
        #else
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: d.0, green: d.1, blue: d.2, alpha: 1) : UIColor(red: l.0, green: l.1, blue: l.2, alpha: 1) })
        #endif
    }
    static let accent2 = pair((0.66, 0.26, 0.12), (0.93, 0.55, 0.40)), graph = pair((0.66, 0.26, 0.12), (0.859, 0.451, 0.286))
    static let done = pair((0.16, 0.49, 0.31), (0.36, 0.72, 0.49)), onDone = pair((1, 1, 1), (0.04, 0.16, 0.09))
    #if os(macOS)
    static let field = Color(nsColor: .textBackgroundColor).opacity(0.7), window = Color(nsColor: .windowBackgroundColor)
    #else
    static let field = Color(uiColor: .secondarySystemBackground), window = Color(uiColor: .systemBackground)
    #endif
}
enum Size {
    #if os(macOS)
    static let tick: CGFloat = 15, row: CGFloat = 8, side: CGFloat = 20, cardHeight: CGFloat? = nil
    static let cardLines = 1, fourWeeks = " in the last 4 weeks"
    #else
    static let tick: CGFloat = 23, row: CGFloat = 11, side: CGFloat = 12, cardHeight: CGFloat? = 74
    static let cardLines = 2, fourWeeks = " in 4 weeks"
    #endif
}

struct Tick: View {
    let done: Bool, label: String, action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: done ? "checkmark.square.fill" : "square").font(.system(size: Size.tick)).foregroundColor(done ? .accent2 : .secondary)
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityValue(done ? "Done" : "Not done")
    }
}

struct Details: View {
    let groups: [DetailGroup]
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(groups.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 2) {
                    if !groups[i].title.isEmpty { Text(groups[i].title).font(.caption.weight(.semibold)).foregroundColor(.accent2) }
                    ForEach(groups[i].lines, id: \.self) { Text($0).font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
            }
        }
    }
}

/// The box ticks. The name opens the workout, opens the details below it, or ticks when there is nothing to open.
struct ItemRow: View {
    @EnvironmentObject var m: Model
    let item: Item, day: Day
    @State private var open = false
    var body: some View {
        let done = m.isDone(item, on: day), opens = item.isWorkout || item.details != nil
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Tick(done: done, label: item.title) { m.toggle(item, on: day) }.disabled(item.isOld)
                Button {
                    if let w = item.week, let i = item.index { m.showWorkout(WorkoutRef(week: w, index: i)) } else if item.details != nil { open.toggle() } else { m.toggle(item, on: day) }
                } label: {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title).foregroundColor(done ? .secondary : .primary)
                            if let n = item.note { Text(n).font(.caption).foregroundColor(.secondary) }
                        }.fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if opens { Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption).foregroundColor(.secondary) }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHidden(!opens).accessibilityLabel("Details for \(item.title)")
            }
            if open, let d = item.details { Details(groups: d).padding(.leading, Size.tick + 9).padding(.bottom, 2) }
        }
    }
}

struct Checklist: View {
    @EnvironmentObject var m: Model
    let day: Day
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let items = m.items(day), last = items.last(where: \.isWorkout)?.id
            ForEach(items) { i in
                Divider(); ItemRow(item: i, day: day).padding(.vertical, Size.row)
                if i.id == last, day == m.today, m.canDoAnother { Button("Do another today") { m.doAnother() }.controlSize(.small).font(.callout).padding(.leading, Size.tick + 9).padding(.bottom, Size.row) }
            }
        }
    }
}

/// Under the checklist: reminders without boxes, what joins later, and tomorrow's menu.
struct Below: View {
    @EnvironmentObject var m: Model
    @State private var open = false
    var body: some View {
        let b = m.builder, soon = b.comingUp(on: m.today)
        VStack(alignment: .leading, spacing: 14) {
            if b.unlocked("always", on: m.today) { part("Always") { ForEach(m.plan.care.always, id: \.self) { line($0) } } }
            if !soon.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Button { open.toggle() } label: {
                        HStack(spacing: 5) { Text("Coming up (\(soon.count))").font(.caption.weight(.semibold)); Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption2); Spacer() }.foregroundColor(.secondary).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if open { ForEach(soon) { row($0) } }
                }
            }
            if let t = b.tomorrowsMenu(on: m.today) {
                part("Tomorrow's menu") { line("Snack: " + t.snack); line("Lunch: " + t.lunch); line("Dinner: " + t.dinner); line("Also: " + t.also); line("Total: " + t.total) }
            }
        }.padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
    }
    func part<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View { VStack(alignment: .leading, spacing: 4) { Text(t).font(.caption.weight(.semibold)).foregroundColor(.secondary); c() } }
    func line(_ t: String) -> some View { Text(t).font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
    func row(_ u: Unlock) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) { Text(u.title).font(.callout); Text(u.place).font(.caption).foregroundColor(.secondary) }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(u.firstShown.short).font(.caption).monospacedDigit().foregroundColor(.secondary)
            Button("Start now") { m.startNow(u.id) }.controlSize(.small).accessibilityLabel("Start \(u.title) now")
        }.padding(.vertical, 2)
    }
}

/// The day's recommended calories and protein.
struct EatToday: View {
    @EnvironmentObject var m: Model
    var body: some View {
        if m.today >= Plan.begins { (Text("Eat today: ").foregroundColor(.secondary) + Text(m.builder.diet(on: m.today).total).fontWeight(.semibold)).monospacedDigit().fixedSize(horizontal: false, vertical: true) }
    }
}
struct Progress2: View {
    @EnvironmentObject var m: Model
    var body: some View {
        let t = m.progressToday
        VStack(alignment: .leading, spacing: 8) {
        EatToday()
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 3) { Text("Workouts done").font(.caption).foregroundColor(.secondary); Text("\(m.workouts.count)").fontWeight(.semibold).monospacedDigit(); Color.clear.frame(height: 6) }.fixedSize().accessibilityElement(children: .combine)
            if t.total > 0 { bar("Today", "\(t.done) of \(t.total) done", t.done, t.total) }
        }
        }
    }
    func bar(_ title: String, _ text: String, _ a: Int, _ b: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundColor(.secondary)
            Text(text).fontWeight(.semibold).monospacedDigit().lineLimit(1)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.12))
                    Capsule().fill(Color.accent2).frame(width: a == 0 ? 0 : max(6, g.size.width * CGFloat(a) / CGFloat(max(b, 1))))
                }
            }.frame(height: 6)
        }.accessibilityElement(children: .combine)
    }
}

/// Work, Content, Creative, Thoughts, Calories, Protein and Spent. Every keystroke is saved.
struct Boxes: View {
    @EnvironmentObject var m: Model
    let day: Day; var small: CGFloat = 70, large: CGFloat = 120
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            editor("Work", small, "work", Binding(get: { m.note("work", on: day) }, set: { m.setNote("work", $0, on: day) }))
            editor("Content", small, "content", Binding(get: { m.note("content", on: day) }, set: { m.setNote("content", $0, on: day) }))
            editor("Creative", small, "creative", Binding(get: { m.note("creative", on: day) }, set: { m.setNote("creative", $0, on: day) }))
            editor("Thoughts", large, nil, Binding(get: { m.thoughts[day] ?? "" }, set: { m.setThoughts($0, on: day) }))
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 10) { NumberBox(title: "Calories", unit: "kcal", key: "calories", day: day); NumberBox(title: "Protein", unit: "g", key: "protein", day: day); NumberBox(title: "Spent", unit: "₹", key: "spent", day: day) }
                DietLine(day: day)
            }
        }.id(day)   // a new day always gets fresh boxes
    }
    func editor(_ t: String, _ h: CGFloat, _ key: String? = nil, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            let done = day >= Plan.begins && key.map { m.isWritten($0, on: day) } == true
            HStack(spacing: 4) { Text(t).foregroundColor(.secondary); if done { Image(systemName: "checkmark").foregroundColor(.accent2).accessibilityLabel("Done") } }.font(.caption.weight(.semibold))
            TextEditor(text: text).font(.body).scrollContentBackground(.hidden).padding(6).frame(height: h)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.field))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.15)))
                .accessibilityLabel("\(t) for \(day.long)")
        }
    }
}
struct NumberBox: View {
    @EnvironmentObject var m: Model
    let title: String, unit: String, key: String, day: Day
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(title) (\(unit))").font(.caption.weight(.semibold)).foregroundColor(.secondary)
            TextField("", text: Binding(get: { m.note(key, on: day) }, set: { m.setNote(key, $0, on: day) })).textFieldStyle(.roundedBorder).monospacedDigit().numberKeys().accessibilityLabel("\(title) in \(unit) for \(day.long)")
        }
    }
}
/// What counts as done for Diet, with a tick once calories and protein are both right.
struct DietLine: View {
    @EnvironmentObject var m: Model
    let day: Day
    var body: some View {
        if day >= Plan.begins {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("Diet: ").fontWeight(.semibold) + Text(m.builder.diet(on: day).text)
                if m.dietDone(on: day) { Image(systemName: "checkmark").fontWeight(.semibold).foregroundColor(.accent2).accessibilityLabel("Done") }
            }.font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct DayTitle: View {
    @EnvironmentObject var m: Model
    let day: Day
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(day.long).font(.title2.weight(.semibold))
            let h = m.builder.header(day)
            if !h.isEmpty { Text(h).foregroundColor(.secondary) }
        }
    }
}
struct OutsidePlan: View {
    @EnvironmentObject var m: Model
    var body: some View {
        Text("Your plan starts on \(Plan.begins.long).")
            .foregroundColor(.secondary).padding(.top, 14)
    }
}

struct ExerciseRows: View {
    let title: String, block: Plan.Block
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.semibold)).foregroundColor(.accent2)
            if let n = block.note { Text(n).font(.caption).foregroundColor(.secondary) }
            ForEach(block.items.indices, id: \.self) { i in
                let e = block.items[i]
                if let n = e.note, n != block.note { Text(n).font(.caption).foregroundColor(.secondary) }
                HStack(alignment: .firstTextBaseline) { Text(e.name); Spacer(); Text(e.sets).fontWeight(.semibold).monospacedDigit() }
                Divider()
            }
        }
    }
}
struct CooldownRows: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(Cooldown.title).font(.caption.weight(.semibold)).foregroundColor(.accent2)
            ForEach(Cooldown.steps, id: \.0) { s in HStack(alignment: .firstTextBaseline) { Text(s.0); Spacer(); Text(s.1).fontWeight(.semibold).monospacedDigit() }; Divider() }
        }
    }
}
struct SessionView: View {
    @EnvironmentObject var m: Model
    let name: String
    var body: some View {
        if let s = m.plan.sessions[name] {
            VStack(alignment: .leading, spacing: 12) {
                Text(name + (s.subtitle.map { " · " + $0.capitalized } ?? "")).font(.headline)
                if let b = s.warmup { ExerciseRows(title: "Warm-up", block: b) }
                if let b = s.workout { ExerciseRows(title: "Workout", block: b) }
                if let p = s.push { ExerciseRows(title: "Push", block: Plan.Block(title: nil, note: nil, items: p)) }
                if let p = s.pull { ExerciseRows(title: "Pull", block: Plan.Block(title: nil, note: nil, items: p)) }
                if let h = s.howTo { Lines(title: "How to do it", lines: h) }
                if s.warmup?.items.contains(where: { $0.name.hasSuffix("*") }) == true { Text(m.plan.starNote).font(.caption).foregroundColor(.secondary) }
            }
        }
    }
}
struct Lines: View {
    let title: String, lines: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.semibold)).foregroundColor(.accent2)
            ForEach(lines, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
struct TreadmillView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        let t = m.plan.treadmill
        VStack(alignment: .leading, spacing: 5) {
            Text("Treadmill walk").font(.headline)
            ForEach([("Time", t.time), ("Incline", t.incline), ("Speed", t.speed)], id: \.0) { r in HStack { Text(r.0); Spacer(); Text(r.1).fontWeight(.semibold).monospacedDigit() }; Divider() }
            Text(t.note).font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
/// One run step by step, with its times on the right.
struct RunView: View {
    let title: String, run: Plan.Run
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) { Text(title); Spacer(); Text("\(Plan.Run.text(run.minutes)) min").monospacedDigit() }.font(.headline)
            if let n = run.note { Text(n).foregroundColor(.secondary) }
            row("Warm up", "5 min")
            ForEach(run.steps.indices, id: \.self) { i in
                let s = run.steps[i]
                if s.times == 1, let p = s.parts.first { row(p.kind.prefix(1).uppercased() + p.kind.dropFirst(), "\(Plan.Run.text(p.min)) min") } else {
                    row(s.parts.map { "\(Plan.Run.text($0.min)) min \($0.kind)" }.joined(separator: " + "), "\(s.times) times")
                }
            }
            row("Cool down", "5 min")
        }
    }
    @ViewBuilder func row(_ a: String, _ b: String) -> some View { HStack(alignment: .firstTextBaseline) { Text(a); Spacer(); Text(b).fontWeight(.semibold).monospacedDigit() }; Divider() }
}
extension View {
    @ViewBuilder func numberKeys() -> some View {
        #if os(iOS)
        keyboardType(.numbersAndPunctuation).autocorrectionDisabled()
        #else
        self
        #endif
    }
    @ViewBuilder func detailSize(short: Bool) -> some View {
        #if os(macOS)
        frame(width: 480, height: short ? 460 : 640).background(QuitFriendlySheet())
        #else
        self
        #endif
    }
}
#if os(macOS)
/// Without this, macOS refuses to quit (or shut down) while the workout details are open.
struct QuitFriendlySheet: NSViewRepresentable {
    final class Probe: NSView { override func viewDidMoveToWindow() { window?.preventsApplicationTerminationWhenModal = false } }
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ v: Probe, context: Context) {}
}
#endif
struct WorkoutDetail: View {
    @EnvironmentObject var m: Model
    let ref: WorkoutRef
    var body: some View {
        let w = m.plan.weeks[ref.week - 1], x = w.workouts[ref.index], done = m.workouts[ref.id]
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(x.label).font(.title2.weight(.semibold))
                Text("Week \(w.week) · \(w.appWeek)").foregroundColor(.secondary)
            }.padding(20)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let g = x.gym { SessionView(name: g) }
                    if w.stage == 1 { TreadmillView() } else if let c = x.cardio {
                        if let r = m.plan.run(w.appWeek, c) {
                            RunView(title: "Run · \(w.appWeek) \(c)", run: r)
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Run").font(.headline); Text("\(w.appWeek) · \(c)")
                                Text("Follow your running app.").font(.caption).foregroundColor(.secondary)
                            }
                        }
                    }
                    if x.cooldown { CooldownRows() }
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                if let d = done { Text("Done \(d.medium)").foregroundColor(.secondary) }
                Spacer()
                Button(done == nil ? "Mark as done" : "Mark as not done") { m.setWorkout(ref, done: done == nil, on: m.today) }
                Button("Close") { m.detail = nil }.keyboardShortcut(.cancelAction)
            }.padding(16)
        }.detailSize(short: x.gym == nil)
    }
}
