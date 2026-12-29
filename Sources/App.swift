import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications

final class DesktopPanel: NSPanel { override var canBecomeKey: Bool { true } }
final class FirstClickView<V: View>: NSHostingView<V> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }

/// A panel that sits on the desktop, above the icons and below every normal window.
@MainActor
final class Desktop: ObservableObject {
    private let m = Model.shared
    private(set) var panel: DesktopPanel?
    static let frameKey = "DesktopPanelFrame"
    @Published var shown: Bool { didSet { m.set("desktop", shown ? "1" : "0"); apply() } }
    @Published private(set) var atLogin = SMAppService.mainApp.status == .enabled
    init() { shown = Model.shared.settings["desktop"] != "0" }
    func setAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { m.problem = "The login setting could not be changed. \(error.localizedDescription)" }
        atLogin = SMAppService.mainApp.status == .enabled
    }
    func apply() {
        guard shown else { panel?.orderOut(nil); return }
        if panel == nil {
            let p = DesktopPanel(contentRect: NSRect(x: 0, y: 0, width: 350, height: 600), styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
            p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
            p.isMovableByWindowBackground = true; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
            p.minSize = NSSize(width: 300, height: 360); p.title = "Today on the desktop"
            p.contentView = FirstClickView(rootView: DesktopView().environmentObject(m))
            // macOS's own frame saving moves the panel to whichever screen has focus, so the exact spot is kept here instead.
            let saved = NSRectFromString(UserDefaults.standard.string(forKey: Desktop.frameKey) ?? "")
            if saved.width > 0, NSScreen.screens.contains(where: { let o = $0.visibleFrame.intersection(saved); return o.width >= 100 && o.height >= 100 }) { p.setFrame(saved, display: false) }
            else if let s = NSScreen.screens.first?.visibleFrame { p.setFrame(NSRect(x: s.maxX - 374, y: max(s.minY + 24, s.maxY - 664), width: 350, height: min(640, s.height - 48)), display: false) }
            for n in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
                NotificationCenter.default.addObserver(forName: n, object: p, queue: .main) { x in
                    if let w = x.object as? NSWindow { UserDefaults.standard.set(NSStringFromRect(w.frame), forKey: Desktop.frameKey) }
                }
            }
            panel = p
        }
        panel?.orderFrontRegardless()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static let desktop = Desktop()
    @MainActor func applicationDidFinishLaunching(_ n: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        AppDelegate.desktop.apply()
        MacSync.shared.apply()
        #if !TESTHOOKS
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()   // this version sends none
        #endif
        #if TESTHOOKS
        TestHooks.start()
        #endif
    }
    @MainActor func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows v: Bool) -> Bool {
        guard Model.shared.mainReady else { return true }
        Model.shared.openApp(); return false
    }
    @MainActor func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { !AppDelegate.desktop.shown }
}

@main
struct CompletePlanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model: Model
    init() {
        #if TESTHOOKS
        TestHooks.configure()
        #endif
        _model = StateObject(wrappedValue: Model.shared)
    }
    var body: some Scene {
        Window("Complete Plan", id: "main") {
            MainView().environmentObject(model).environmentObject(AppDelegate.desktop)
        }
        .defaultSize(width: 1080, height: 760)
        .commands {
            CommandGroup(replacing: .appSettings) { Button("Settings…") { model.screen = .settings; model.openMain() }.keyboardShortcut(",") }
            CommandGroup(after: .importExport) { Button("Export Backup…") { model.exportBackup() } }
            CommandMenu("Go") {
                ForEach(Array(Screen.allCases.enumerated()), id: \.element) { i, s in
                    Button(s.rawValue) { model.openDay = nil; model.screen = s; model.openMain() }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
            }
        }
    }
}
