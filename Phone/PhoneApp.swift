import Combine
import SwiftUI

@main
struct CompletePlanPhone: App {
    @StateObject private var model: Model
    @Environment(\.scenePhase) private var phase
    private let everyMinute = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
    init() {
        #if DEBUG
        if let n = UserDefaults.standard.string(forKey: "testNow").flatMap({ ISO8601DateFormatter().date(from: $0) }) { Clock.offset = n.timeIntervalSinceNow }
        #endif
        _model = StateObject(wrappedValue: Model.shared)
        Model.shared.onChange = { PhoneSync.shared.syncSoon() }
    }
    var body: some Scene {
        WindowGroup {
            PhoneMain().environmentObject(model).environmentObject(PhoneSync.shared).tint(.accent2)
                .onReceive(everyMinute) { _ in if phase == .active { PhoneSync.shared.sync() } }
        }.onChange(of: phase) { p in
            if p == .active { PhoneSync.shared.sync() }
            if p == .background { finish() }
        }
    }
    /// Sends the last changes when the app is left, in the few seconds iOS allows.
    private func finish() {
        guard PhoneSync.shared.paired else { return }
        var id = UIBackgroundTaskIdentifier.invalid
        id = UIApplication.shared.beginBackgroundTask { UIApplication.shared.endBackgroundTask(id) }
        Task { @MainActor in await PhoneSync.shared.syncAndWait(); UIApplication.shared.endBackgroundTask(id) }
    }
}

struct PhoneMain: View {
    @EnvironmentObject var m: Model
    var body: some View {
        TabView(selection: $m.screen) {
            PhoneSummary().tabItem { Label("Summary", systemImage: Screen.summary.icon) }.tag(Screen.summary)
            PhoneDay(day: m.today).tabItem { Label("Today", systemImage: Screen.today.icon) }.tag(Screen.today)
            NavigationStack { GymView().navigationTitle("Gym").toolbar(.hidden, for: .navigationBar) }.tabItem { Label("Gym", systemImage: Screen.gym.icon) }.tag(Screen.gym)
            PhoneSettings().tabItem { Label("Settings", systemImage: Screen.settings.icon) }.tag(Screen.settings)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let p = m.problem { HStack { Image(systemName: "exclamationmark.triangle"); Text(p).font(.callout); Spacer(); Button("Dismiss") { m.problem = nil } }.padding(10).background(Color.yellow.opacity(0.25)) }
        }
        .sheet(item: $m.detail) { WorkoutDetail(ref: $0).environmentObject(m) }
    }
}

struct PhoneSummary: View {
    @EnvironmentObject var m: Model
    var body: some View {
        NavigationStack {
            SummaryView().navigationTitle("Summary").toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: Binding(get: { m.openDay != nil }, set: { if !$0 { m.openDay = nil } })) {
                    if let d = m.openDay {
                        PhoneDay(day: d).navigationBarTitleDisplayMode(.inline).toolbar {
                            ToolbarItemGroup(placement: .navigationBarTrailing) {
                                Button { m.open(d.adding(days: -1)) } label: { Image(systemName: "chevron.left") }.disabled(d <= Plan.begins).accessibilityLabel("Previous day")
                                Button { m.open(d.adding(days: 1)) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Next day")
                            }
                        }
                    }
                }
        }
    }
}

/// Today, or a past day opened from the Summary.
struct PhoneDay: View {
    @EnvironmentObject var m: Model
    @EnvironmentObject var sync: PhoneSync
    let day: Day
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                DayTitle(day: day)
                if day == m.today { Progress2() }
                if m.items(day).isEmpty { OutsidePlan() } else { VStack(alignment: .leading, spacing: 0) { Checklist(day: day); Divider() } }
                Boxes(day: day, small: 70, large: 120)
                if day == m.today, !m.items(day).isEmpty { Below() }
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(day).scrollDismissesKeyboard(.interactively).refreshable { await sync.syncAndWait() }
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) } } }
    }
}

struct PhoneSettings: View {
    @EnvironmentObject var m: Model
    @EnvironmentObject var sync: PhoneSync
    @State private var code = ""
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if sync.paired {
                        HStack { Text("Last synced"); Spacer(); Text(sync.last.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Not yet").foregroundColor(.secondary) }
                        Button { sync.sync() } label: { HStack { Text("Sync now"); Spacer(); if sync.state == .working { ProgressView() } } }.disabled(sync.state == .working)
                        if case .failed(let t) = sync.state { Text(t).font(.callout).foregroundColor(.secondary) }
                        Button("Disconnect from this Mac", role: .destructive) { sync.forget() }
                    } else {
                        TextField("Code from your Mac", text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled().font(.body.monospaced())
                        Button("Connect") { sync.pair(code); code = "" }.disabled(!PairingCode.complete(code))
                    }
                } header: { Text("Mac") } footer: {
                    Text(sync.paired ? "Syncs when you open the app and after each change, if your Mac is awake on the same Wi-Fi with Complete Plan open. Otherwise everything is kept here until next time." : "On your Mac, open Complete Plan, go to Settings and turn on “Sync with my iPhone over Wi-Fi”. Then type the code it shows.")
                }
                let early = Unlock.all.filter { m.settings["early." + $0.id] != nil }
                if !early.isEmpty { Section("Started early") { ForEach(early) { u in HStack { Text(u.title); Spacer(); Button("Undo") { m.set("early." + u.id, nil) } } } } }
                if let d = Expiry.date { Section { HStack { Text("Reinstall before"); Spacer(); Text(d.formatted(date: .abbreviated, time: .shortened)).foregroundColor(.secondary) } } footer: { Text("Apple's limit for apps installed with a free account. Your data stays when you reinstall from the Mac.") } }
            }.navigationTitle("Settings")
        }
    }
}

/// When Apple's permission for this copy runs out, read from the app itself.
enum Expiry {
    static let date = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision").flatMap { try? Data(contentsOf: $0) }.flatMap(read)
    static func read(_ d: Data) -> Date? {
        guard let a = d.range(of: Data("<?xml".utf8)), let b = d.range(of: Data("</plist>".utf8)) else { return nil }
        return ((try? PropertyListSerialization.propertyList(from: d[a.lowerBound..<b.upperBound], format: nil)) as? [String: Any])?["ExpirationDate"] as? Date
    }
}
