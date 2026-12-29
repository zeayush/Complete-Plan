import SwiftUI

/// The whole training plan: every exercise by stage, and every week in order.
struct GymView: View {
    @EnvironmentObject var m: Model
    @State private var tab = "Exercises"
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Gym").font(.title2.weight(.semibold))
                Spacer()
                Picker("Section", selection: $tab) { ForEach(["Exercises"] + (m.plan.runs.isEmpty ? [] : ["Runs"]) + ["Weeks"] + (m.oldWorkouts.isEmpty ? [] : ["Old plan"]), id: \.self) { Text($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            switch tab {
            case "Runs": Runs()
            case "Weeks": GymWeeks()
            case "Old plan": OldPlan()
            default: Exercises()
            }
        }.padding(.horizontal, Size.side * 1.2).padding(.top, Size.side).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Opens at the stage you are in; the others open with a click.
private struct Exercises: View {
    @EnvironmentObject var m: Model
    @State private var open: Set<Int>?
    var body: some View {
        let b = m.builder, next = b.next(on: m.today), now = Plan.stages.firstIndex { $0.weeks.contains(next?.week ?? 0) }, shown = open ?? Set([now ?? 0])
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let n = next {
                    Button { m.detail = WorkoutRef(week: n.week, index: n.index) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) { Text("Next workout").font(.caption).foregroundColor(.secondary); Text(n.workout.label).font(.headline); Text("Week \(n.week) · \(b.planWeek(on: m.today)?.appWeek ?? "")").font(.callout).foregroundColor(.secondary) }
                            Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                        }.padding(12).background(RoundedRectangle(cornerRadius: 8).fill(Color.accent2.opacity(0.14))).contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.bottom, 10)
                } else { Text("All workouts done.").foregroundColor(.secondary).padding(.bottom, 10) }
                ForEach(Plan.stages.indices, id: \.self) { i in
                    let s = Plan.stages[i], on = shown.contains(i)
                    Button { var x = shown; if on { x.remove(i) } else { x.insert(i) }; open = x } label: {
                        HStack { Text(s.title).font(.headline); if i == now { Text("You're here").font(.caption).foregroundColor(.accent2) }; Spacer(); Image(systemName: on ? "chevron.down" : "chevron.right").font(.caption).foregroundColor(.secondary) }.padding(.vertical, 12).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityValue(on ? "Open" : "Closed")
                    if on {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 28, alignment: .top)], alignment: .leading, spacing: 28) {
                            ForEach(s.sessions, id: \.self) { SessionView(name: $0) }
                            if i == 0 { TreadmillView() }
                            CooldownRows()
                        }.padding(.bottom, 20)
                    }
                    Divider()
                }
                Text("The 5-min cooldown comes after gym + cardio, and after MMA.").font(.caption).foregroundColor(.secondary).padding(.vertical, 14)
            }.padding(.trailing, Size.side * 0.7)
        }
    }
}

/// Every run of the three running apps. Opens at the one you are in.
private struct Runs: View {
    @EnvironmentObject var m: Model
    @State private var open: Set<String>?
    var body: some View {
        let now = m.builder.planWeek(on: m.today)?.appWeek ?? "", apps = ["10K", "21K", "42K"], here = apps.first { now.hasPrefix($0) }, shown = open ?? Set([here ?? "10K"])
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Every run also has a 5 min warm-up and a 5 min cool-down, counted in its total.").font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true).padding(.bottom, 6)
                    ForEach(apps, id: \.self) { a in
                        let on = shown.contains(a)
                        Button { var x = shown; if on { x.remove(a) } else { x.insert(a) }; open = x } label: {
                            HStack { Text(a).font(.headline); if a == here { Text("You're here").font(.caption).foregroundColor(.accent2) }; Spacer(); Image(systemName: on ? "chevron.down" : "chevron.right").font(.caption).foregroundColor(.secondary) }.padding(.vertical, 12).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityValue(on ? "Open" : "Closed")
                        if on { ForEach(1...16, id: \.self) { w in if let r = m.plan.runs["\(a) W\(w)"] { RunWeek(title: "\(a) W\(w)", runs: r, current: now == "\(a) W\(w)").id("\(a) W\(w)") } } }
                        Divider()
                    }
                }.padding(.trailing, Size.side * 0.7)
            }.onAppear { if here != nil, !now.hasSuffix(" W1") { DispatchQueue.main.async { proxy.scrollTo(now, anchor: .center) } } }
        }
    }
}
private struct RunWeek: View {
    let title: String, runs: [Plan.Run], current: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text(title).fontWeight(.semibold).monospacedDigit(); Spacer(); if current { Text("You're here").font(.caption).foregroundColor(.accent2) } }
            ForEach(runs, id: \.day) { r in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(r.day).foregroundColor(.secondary).monospacedDigit().frame(width: 28, alignment: .leading)
                    Text((r.line + (r.note.map { " · " + $0 } ?? "")).replacingOccurrences(of: " min ", with: "\u{a0}min\u{a0}").replacingOccurrences(of: " × ", with: "\u{a0}×\u{a0}")).fixedSize(horizontal: false, vertical: true)   // lines never break inside "3 min run"
                    Spacer(minLength: 0)
                    Text("\(Plan.Run.text(r.minutes)) min").fontWeight(.semibold).monospacedDigit().fixedSize()
                }.accessibilityElement(children: .combine)
            }
        }.padding(.vertical, 10).padding(.horizontal, 8).background(RoundedRectangle(cornerRadius: 6).fill(current ? Color.accent2.opacity(0.14) : .clear))
    }
}

private struct GymWeeks: View {
    @EnvironmentObject var m: Model
    var body: some View {
        let now = m.builder.planWeek(on: m.today)?.week
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 8) {
                if let j = m.jump { HStack { Text("You jumped to week \(j.week).").foregroundColor(.secondary); Button("Go back to my first unticked") { m.jump(to: nil) }.controlSize(.small) }.font(.callout) }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(m.plan.weeks, id: \.week) { w in
                            VStack(alignment: .leading, spacing: 0) {
                                if let s = Plan.stages.first(where: { $0.weeks.lowerBound == w.week }) { Text(s.title).font(.caption.weight(.semibold)).foregroundColor(.secondary).padding(.top, 14).padding(.bottom, 6) }
                                WeekRow(week: w, current: w.week == now)
                                Divider()
                            }.id(w.week)
                        }
                    }.padding(.trailing, Size.side * 0.7)
                }
            }.onAppear { if let c = now, c > 2 { DispatchQueue.main.async { proxy.scrollTo(c, anchor: .center) } } }
                .onChange(of: m.jump?.week) { _ in DispatchQueue.main.async { if let c = m.builder.planWeek(on: m.today)?.week { proxy.scrollTo(c, anchor: .center) } } }
        }
    }
}
private struct WeekRow: View {
    @EnvironmentObject var m: Model
    let week: Plan.Week, current: Bool
    var body: some View {
        let left = week.workouts.indices.contains { m.workouts["\(week.week).\($0)"] == nil }
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Week \(week.week)").fontWeight(.semibold).monospacedDigit(); Text(week.appWeek).foregroundColor(.secondary)
                Spacer()
                if current { Text("You're here").font(.caption).foregroundColor(.accent2) } else if left { Button("Jump here") { m.jump(to: week.week) }.controlSize(.small).font(.caption).accessibilityLabel("Jump to week \(week.week)") }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), alignment: .leading)], alignment: .leading, spacing: Size.row * 0.8) {
                ForEach(week.workouts.indices, id: \.self) { i in
                    let w = week.workouts[i], r = WorkoutRef(week: week.week, index: i), done = m.workouts[r.id] != nil
                    HStack(spacing: 7) {
                        Tick(done: done, label: w.label) { m.setWorkout(r, done: !done, on: m.today) }
                        Button { m.detail = r } label: { Text(w.label).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                }
            }
        }.padding(.vertical, 9).padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 6).fill(current ? Color.accent2.opacity(0.14) : .clear))
            .accessibilityElement(children: .contain)
    }
}

/// Workouts ticked in the plan before this one. Nothing here can be changed.
private struct OldPlan: View {
    @EnvironmentObject var m: Model
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("\(m.oldWorkouts.count) workouts from your old plan. They can't be changed here.").foregroundColor(.secondary).padding(.bottom, 10)
                ForEach(m.oldWorkouts.sorted { ($0.value, $0.key) < ($1.value, $1.key) }, id: \.key) { k, d in
                    HStack { Text(m.plan.oldLabels[k] ?? "Workout"); Spacer(); Text(d.medium).foregroundColor(.secondary).monospacedDigit() }.padding(.vertical, 7); Divider()
                }
            }.padding(.trailing, Size.side * 0.7)
        }
    }
}
