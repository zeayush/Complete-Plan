import SwiftUI

struct TodayView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 12) {
                DayTitle(day: m.today); Progress2()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if m.items(m.today).isEmpty { OutsidePlan() } else { Checklist(day: m.today); Divider(); Below() }
                    }.padding(.trailing, 14).frame(maxWidth: .infinity, alignment: .leading)
                }.id(m.today)
            }.frame(maxWidth: 720)
            ScrollView { Boxes(day: m.today).padding(.trailing, 2) }.frame(width: 290)
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Food + care

struct PlanView: View {
    @State var tab = "Food"
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(tab).font(.title2.weight(.semibold))
                Spacer()
                Picker("Section", selection: $tab) { ForEach(["Food", "Care"], id: \.self) { Text($0) } }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            ScrollView { Group { if tab == "Care" { CareView() } else { FoodView() } }.padding(.trailing, 14) }
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
struct FoodView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        let d = m.plan.diet
        VStack(alignment: .leading, spacing: 20) {
            if m.today >= Plan.begins {
                VStack(alignment: .leading, spacing: 6) {
                    EatToday()
                    HStack(spacing: 10) { NumberBox(title: "Calories", unit: "kcal", key: "calories", day: m.today); NumberBox(title: "Protein", unit: "g", key: "protein", day: m.today) }.frame(width: 260)
                    DietLine(day: m.today)
                }
            }
            Grid(alignment: .topLeading, horizontalSpacing: 20, verticalSpacing: 9) {
                head(["Day", "Snack, with coffee", "Lunch", "Dinner", "Day total, weeks 1–19"])
                ForEach(Day.names, id: \.self) { k in
                    let x = d.menu[k]!
                    Divider(); GridRow { Text(k).fontWeight(.semibold); Text(x.snack); Text(x.lunch.joined(separator: "\n")); Text(x.dinner.joined(separator: "\n")); Text("\(x.kcal)\n\(x.protein)").foregroundColor(.secondary) }
                }
            }.fixedSize(horizontal: false, vertical: true)
            Text("All amounts are cooked.").font(.caption).foregroundColor(.secondary)
            facts("Every day, included in the totals", ["Shake", "Milk", "Fruit", "Vegetables"].map { ($0, d.everyDay[$0]!) })
            facts("When to eat more", ["MMA days", "Long run days, from 21K", "Weeks 48–75, every day"].map { ($0.hasPrefix("Weeks") ? "From week 48, every day" : $0, d.addOns[$0]!) } + [("One extra is", d.oneExtra), ("Daily average", d.dailyAverage)])
            Grid(alignment: .topLeading, horizontalSpacing: 20, verticalSpacing: 9) {
                head(["When to eat", "Morning training", "Evening training", "Rest day"])
                ForEach(["Before training", "Training", "Coffee + snack", "Lunch", "Shake", "Dinner"], id: \.self) { k in
                    Divider(); GridRow { Text(k).fontWeight(.semibold); ForEach(0..<3, id: \.self) { Text(d.times[k]![$0]) } }
                }
            }.fixedSize(horizontal: false, vertical: true)
            ForEach(d.notes, id: \.self) { Text($0).foregroundColor(.secondary) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    func head(_ t: [String]) -> some View { GridRow { ForEach(t, id: \.self) { Text($0).font(.caption.weight(.semibold)).foregroundColor(.secondary) } } }
    func facts(_ t: String, _ r: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 5) { Text(t).font(.headline); ForEach(r, id: \.0) { a in Text(a.0 + ": ").fontWeight(.semibold) + Text(a.1) } }
    }
}
struct CareView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        let c = m.plan.care, gear = c.daily["After training"]![4]
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 28, alignment: .topLeading)], alignment: .leading, spacing: 24) {
            Group {
            VStack(alignment: .leading, spacing: 6) {
                list("Every day", [Row("7–8 hrs sleep", "sleep"), Row("SkinCare", "skincare"), Row("Reading", "reading")])
                auto("Work, when you write in its box", m.isWritten("work", on: m.today)); auto("Content, when you write in its box", m.isWritten("content", on: m.today)); auto("Creative, when you write in its box", m.isWritten("creative", on: m.today))
                auto("Diet, from calories and protein", m.dietDone(on: m.today))
            }
            list("SkinCare · Morning", rows(["Cleanser", from("Vitamin C serum", "vitaminC"), "Moisturizer", c.daily["Morning"]![1], c.daily["Morning"]![2]]))
            list("SkinCare · After shower", rows([from("AHA-BHA body wash on chest and back, MMA days + Sunday", "bodywash"), "Normal moisturizer on forearm + buttock patches"]))
            list("SkinCare · Night", rows(["Cleanser", from("Face exfoliation, Sunday", "exfoliation"), from("Retinoid, Mon + Fri until 24 Jan 2027, then Mon/Wed/Fri", "retinoid"), "Moisturizer on face, neck and under eyes", from("Moisturizer on hands + feet", "handsFeet")]))
            list("After gym + cardio, and after MMA", [Row(Cooldown.title, "cooldown")] + rows(Cooldown.details[0].lines))
            }
            Group {
            list("Tue, Thu, Sat, Sun", [Row("Shampoo + conditioner", "hair")])
            list("Sunday", [Row("Nails", "sun.nails"), Row("Wash towels", "sun.towels"), Row("Clean MMA gear", "sun.gear"), Row(from(c.weekly[7], "shoes"), "sun.shoes"), Row("Trim chest, stomach, armpits · from week 44", "sun.chest")], "MMA gear: \(gear). \(c.weekly[6]).")
            list("1st of the month", [Row("Beard + hair trim", "due.trim"), Row(c.monthly[1], "due.photos"), Row(c.monthly[2], "due.shoes"), Row(c.monthly[4] + " (Jan, Apr, Jul, Oct)", "due.mouthguard"), Row(c.monthly[6] + " (Jan, Jul)", "due.dentist")])
            list("Beard + hair trim", rows(["Haircut", "Beard trim + clean neck and cheek lines", from("Eyebrows, nose + ear hair", "brows")]))
            list("Occasional", [Row("Change bedsheet + pillowcase, first Sunday of the month", "due.bedsheet"), Row(c.monthly[5], "due.clothes")])
            list("Once", [Row("Full body check", "due.body")] + rows(c.yearly + ["Skin check: ringworm, ingrown hairs, ear swelling"]), c.yearlyNote)
            list(from("Always", "always"), rows(c.always))
            }
        }
    }
    /// A line of the care plan. Those with an id get a tick box on the days they are on the checklist.
    struct Row { let text: String, id: String?; init(_ t: String, _ i: String? = nil) { text = t; id = i } }
    func rows(_ l: [String]) -> [Row] { l.map { Row($0) } }
    /// Ticks itself, from what is written on the Today page.
    @ViewBuilder func auto(_ t: String, _ done: Bool) -> some View {
        let on = m.today >= Plan.begins
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if on { Image(systemName: done ? "checkmark" : "minus").font(.system(size: Size.tick * 0.8)).foregroundColor(done ? .accent2 : .secondary).frame(width: Size.tick).accessibilityLabel(done ? "Done" : "Not done") }
            Text(t).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
    }
    /// Adds the date to anything that has not started yet.
    func from(_ t: String, _ id: String) -> String {
        guard let u = m.builder.comingUp(on: m.today).first(where: { $0.id == id }) else { return t }
        return "\(t) · from \(u.firstShown.short)"
    }
    func list(_ t: String, _ r: [Row], _ note: String? = nil) -> some View {
        let today = m.items(m.today), ids = Set(today.map(\.id)), ticks = r.contains { $0.id.map(ids.contains) ?? false }
        return VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.headline)
            ForEach(r.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let x = today.first(where: { $0.id == r[i].id }) { Tick(done: m.isDone(x, on: m.today), label: x.title) { m.toggle(x, on: m.today) }.frame(width: Size.tick) } else if ticks { Color.clear.frame(width: Size.tick, height: 1) }
                    Text(r[i].text).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let note { Text(note).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var m: Model
    @EnvironmentObject var desktop: Desktop
    var body: some View {
        Form {
            Section("Desktop") {
                Toggle("Show today on the desktop", isOn: $desktop.shown)
                Toggle("Open Complete Plan when I log in", isOn: Binding(get: { desktop.atLogin }, set: { desktop.setAtLogin($0) }))
                Text("The desktop panel needs the app running. Closing the main window keeps the panel; quitting the app removes it.").font(.caption).foregroundColor(.secondary)
            }
            let early = Unlock.all.filter { m.settings["early." + $0.id] != nil }
            if !early.isEmpty {
                Section("Started early") { ForEach(early) { u in HStack { Text(u.title); Spacer(); Button("Undo") { m.set("early." + u.id, nil) } } } }
            }
            PhoneSection()
            Section("Backup") {
                HStack { Text("All ticks, boxes, thoughts and settings in one file"); Spacer(); Button("Export backup…") { m.exportBackup() } }
                Text("Your data is kept on this Mac, and on your iPhone if you sync. On this Mac it is in \(Model.dataDirectory.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")).").font(.caption).foregroundColor(.secondary).textSelection(.enabled)
            }
        }.formStyle(.grouped)
    }
}
// MARK: - Windows

struct MainView: View {
    @EnvironmentObject var m: Model
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        NavigationSplitView {
            List(Screen.allCases, selection: Binding(get: { m.screen }, set: { if let s = $0 { m.openDay = nil; m.screen = s } })) { s in Label(s.rawValue, systemImage: s.icon).tag(s) }
                .navigationSplitViewColumnWidth(min: 150, ideal: 165, max: 220)
        } detail: {
            VStack(spacing: 0) {
                if let p = m.problem {
                    HStack { Image(systemName: "exclamationmark.triangle"); Text(p); Spacer(); Button("Dismiss") { m.problem = nil } }.padding(10).background(Color.yellow.opacity(0.25))
                }
                switch m.screen { case .summary: SummaryScreen(); case .today: TodayView(); case .gym: GymView(); case .plan: PlanView(); case .expenditure: ExpenditureView(); case .settings: SettingsView() }
            }.navigationTitle("Complete Plan")
        }
        .frame(minWidth: 940, minHeight: 560)
        .sheet(item: $m.detail) { WorkoutDetail(ref: $0).environmentObject(m) }
        .onAppear { m.mainReady = true; m.openMain = {
            openWindow(id: "main")
            #if !TESTHOOKS
            NSApp.activate(ignoringOtherApps: true)
            #endif
        } }
    }
}

struct DesktopView: View {
    @EnvironmentObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(Day.longNames[m.today.weekdayIndex]) \(m.today.d) \(Day.months[m.today.m - 1])").font(.headline)
                    let h = m.builder.header(m.today); if !h.isEmpty { Text(h).font(.caption).foregroundColor(.secondary) }
                }
                Spacer(); Button("Open") { m.openApp() }.controlSize(.small)
            }
            Progress2().font(.callout)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if m.items(m.today).isEmpty { OutsidePlan() } else { Checklist(day: m.today); Divider() }
                    Boxes(day: m.today, small: 44, large: 60)
                    if !m.items(m.today).isEmpty { Below() }
                }.padding(.trailing, 10).frame(maxWidth: .infinity, alignment: .leading)
            }.id(m.today)
        }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.regularMaterial).clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.primary.opacity(0.12)))
    }
}
