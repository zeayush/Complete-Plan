import AppKit
import SwiftUI
/// Compiled only into the test build. The app that gets installed contains none of this.
/// --data DIR (required)  --now 2026-12-28T23:59:50  --do "a;b"  --log FILE  --shots DIR  --screen Plan  --look dark
@MainActor enum TestHooks {
    static var a: [String: String] = [:]
    static func configure() {
        let v = CommandLine.arguments; var i = 1
        while i + 1 < v.count { if v[i].hasPrefix("--") { a[String(v[i].dropFirst(2))] = v[i + 1]; i += 2 } else { i += 1 } }
        NSApplication.shared.setActivationPolicy(.accessory)   // a test run must never take the keyboard
        guard let d = a["data"] else { fatalError("the test build needs --data") }
        Model.dataDirectory = URL(fileURLWithPath: d)
        MacSync.testCode = a["code"]
        if let n = a["now"] { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"; Clock.offset = f.date(from: n)!.timeIntervalSinceNow }
    }
    static func log(_ why: String) {
        let m = Model.shared, p = m.progressToday
        let s = "\(why) | today=\(m.today) ticked=\(p.done)/\(p.total) workouts=\(m.workouts.count) thoughts=\(m.thoughts.map { "\($0.key):\($0.value)" }.sorted()) notes=\(m.log.map { d, v in "\(d):\(v.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" })" }.sorted()) old=\(m.oldWorkouts.count) header=\(m.builder.header(m.today)) due=\(m.items(m.today).filter(\.isDue).count)\n"
        guard let f = a["log"] else { return }
        if !FileManager.default.fileExists(atPath: f) { FileManager.default.createFile(atPath: f, contents: nil) }
        let h = FileHandle(forWritingAtPath: f)!; h.seekToEndOfFile(); h.write(s.data(using: .utf8)!); h.closeFile()
    }
    static func start() {
        let m = Model.shared
        if let l = a["look"] { NSApp.appearance = NSAppearance(named: l == "dark" ? .darkAqua : .aqua) }
        if let s = a["screen"].flatMap(Screen.init) { m.screen = s }
        if let d = a["openday"].flatMap({ Day($0) }) { m.open(d) }
        if let z = a["size"]?.split(separator: "x").compactMap({ Double($0) }) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { NSApp.windows.first { $0.title == "Complete Plan" }?.setContentSize(NSSize(width: z[0], height: z[1])) } }
        log("start")
        for step in (a["do"] ?? "").split(separator: ";").map(String.init) {
            let p = step.split(separator: "=", maxSplits: 1).map(String.init)
            switch p[0] {
            case "tick": if let i = m.items(m.today).first(where: { $0.id == p[1] }) { m.toggle(i, on: m.today) } else { log("NO ITEM \(p[1])") }
            case "tickdue": for i in m.items(m.today) where i.isDue { m.toggle(i, on: m.today) }
            case "note": let q = p[1].split(separator: ":", maxSplits: 1).map(String.init); m.setNote(q[0], q[1], on: m.today)
            case "early": m.startNow(p[1])
            case "pasttick": let q = p[1].split(separator: ":").map(String.init), d = Day(q[0])!; if let i = m.items(d).first(where: { $0.id == q[1] }) { m.toggle(i, on: d) } else { log("NO ITEM \(p[1])") }
            case "another": m.doAnother()
            case "jump": m.jump(to: Int(p[1]))
            case "month": m.month = Day(p[1])
            case "list": log("LIST " + m.items(m.today).map { (m.isDone($0, on: m.today) ? "[x] " : "[ ] ") + $0.title }.joined(separator: " | "))
            case "past": let d = Day(p[1])!; log("PAST \(d) " + m.items(d).map { (m.isDone($0, on: d) ? "[x] " : "[ ] ") + $0.title }.joined(separator: " | "))
            case "think": m.setThoughts(p[1], on: m.today)
            case "workout": let q = p[1].split(separator: ".").map { Int($0)! }; m.setWorkout(WorkoutRef(week: q[0], index: q[1]), done: true, on: m.today)
            case "detail": let q = p[1].split(separator: ".").map { Int($0)! }; m.detail = WorkoutRef(week: q[0], index: q[1])
            default: log("UNKNOWN \(step)")
            }
        }
        if a["do"] != nil { log("after actions") }
        let old = m.onChange; var last = m.today
        m.onChange = { old(); if a["logchanges"] != nil { log("changed") }; if m.today != last { last = m.today; log("day changed") } }
        if let r = a["movepanel"] { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NSApp.windows.first { $0 is DesktopPanel }?.setFrame(NSRectFromString(r), display: true) } }
        if a["closequit"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { NSApp.windows.first { $0.title == "Complete Plan" }?.performClose(nil) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { log("quitting with main closed"); NSApp.terminate(nil) }
            return
        }
        if a["bgopen"] != nil {
            func main() -> Bool { NSApp.windows.contains { $0.title == "Complete Plan" && $0.isVisible } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { log("background start: main visible \(main())"); m.openMain() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { log("after Open: main visible \(main())"); exit(0) }
            return
        }
        if a["gestures"] != nil { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { gestures { NSApp.terminate(nil) } }; return }
        if let g = a["graphpanel"] {   // a borderless window can never take the keyboard; "click:x,y" or "hover:x,y"
            let w = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 915, height: 700), styleMask: .borderless, backing: .buffered, defer: false)
            w.title = "graph"; w.isReleasedWhenClosed = false; w.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            let v = FirstClickView(rootView: AnyView(a["screen"] == "Summary" ? AnyView(SummaryScreen()) : AnyView(ExpenditureView())).environmentObject(m).background(Color(nsColor: .windowBackgroundColor))); w.contentView = v; w.orderFrontRegardless()
            let q = g.split(separator: ":"), xy = q[1].split(separator: ",").map { Double($0)! }, at = NSPoint(x: xy[0], y: 700 - xy[1])
            func e(_ t: NSEvent.EventType) -> NSEvent { NSEvent.mouseEvent(with: t, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if q[0] == "click" { w.sendEvent(e(.leftMouseDown)); w.sendEvent(e(.leftMouseUp)) } else { v.mouseMoved(with: e(.mouseMoved)) } }
        }
        for (n, c) in (a["click"] ?? "").split(separator: ";").enumerated() {   // desktop:x,y or main:x,y from the top left
            let q = c.split(separator: ":"), xy = q[1].split(separator: ",").map { Double($0)! }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2 + 0.25 * Double(n)) {
                guard let w = NSApp.windows.first(where: { q[0] == "desktop" ? $0 is DesktopPanel : $0.title == "Complete Plan" }) else { return log("NO WINDOW") }
                for t in (q.count > 2 ? [NSEvent.EventType.leftMouseDown, .leftMouseDragged] : [.leftMouseDown, .leftMouseUp]) {
                    NSApp.postEvent(NSEvent.mouseEvent(with: t, location: NSPoint(x: xy[0], y: w.frame.height - xy[1]), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
                }
            }
        }
        if let d = a["shots"] { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { shots(d); DispatchQueue.global().asyncAfter(deadline: .now() + 3) { fputs("QUIT BLOCKED\n", stderr); exit(9) }; NSApp.terminate(nil) } }
    }
    static func find(_ v: NSView) -> NSTextView? { if let t = v as? NSTextView { return t }; for s in v.subviews { if let t = find(s) { return t } }; return nil }
    /// Real mouse and keyboard events sent to the windows, then the close and reopen path.
    static func gestures(_ done: @escaping () -> Void) {
        guard let p = NSApp.windows.first(where: { $0 is DesktopPanel }), let main = NSApp.windows.first(where: { $0.title == "Complete Plan" }) else { log("NO WINDOWS"); return done() }
        func click(_ w: NSWindow, _ x: CGFloat, _ y: CGFloat) {
            for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                NSApp.postEvent(NSEvent.mouseEvent(with: t, location: NSPoint(x: x, y: w.frame.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
            }
        }
        let n = CGWindowLevelForKey(.normalWindow), i = CGWindowLevelForKey(.desktopIconWindow)
        log("app active \(NSApp.isActive); panel level \(p.level.rawValue): above icons \(p.level.rawValue > Int(i)), below windows \(p.level.rawValue < Int(n))")
        let steps: [() -> Void] = [
            { click(p, 24, 124) }, { log("clicked a box on the desktop panel") },
            { click(p, 24, 124) }, { log("clicked it again") },
            { 
              if let t = find(p.contentView!) { t.insertText("hello", replacementRange: NSRange(location: NSNotFound, length: 0)) } else { log("NO TEXT VIEW") } },
            { log("typed on the desktop panel") },
            { main.performClose(nil) }, { log("closed main: main visible \(main.isVisible), panel visible \(p.isVisible)") },
            { click(p, 313, 25) }, {}, { log("clicked Open: main visible \(NSApp.windows.contains { $0.title == "Complete Plan" && $0.isVisible })") }, done]
        for (k, s) in steps.enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 * Double(k), execute: s) }
    }
    static func shots(_ dir: String) {
        for w in NSApp.windows where w.isVisible && w.frame.width > 200 {
            guard let v = w.contentView?.superview ?? w.contentView, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { continue }
            v.cacheDisplay(in: v.bounds, to: r)
            let kind = w.title == "graph" ? "graph" : w is DesktopPanel ? "desktop" : w.sheetParent != nil ? "sheet" : "main"
            try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(a["name"] ?? "shot")-\(kind).png"))
        }
    }
}
