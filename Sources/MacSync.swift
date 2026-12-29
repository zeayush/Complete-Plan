import SwiftUI

/// The Mac's half of syncing. Off until it is turned on in Settings; the phone always starts the conversation.
@MainActor
final class MacSync: ObservableObject {
    static let shared = MacSync()
    static var testCode: String?             // only ever set by the test build
    private let m = Model.shared, box = UserDefaults.standard
    private var server: SyncServer?
    @Published private(set) var on: Bool
    @Published private(set) var code: String
    @Published private(set) var last: Date?
    @Published private(set) var trouble: String?
    private init() {
        on = MacSync.testCode != nil || box.bool(forKey: "SyncOn")
        code = MacSync.testCode ?? box.string(forKey: "SyncCode") ?? ""
        last = box.object(forKey: "SyncLast") as? Date
    }
    func set(_ v: Bool) { on = v; box.set(v, forKey: "SyncOn"); if v, code.isEmpty { newCode() } else { apply() } }
    /// A phone paired with the old code can't connect any more.
    func newCode() { code = PairingCode.new(); last = nil; box.set(code, forKey: "SyncCode"); box.removeObject(forKey: "SyncLast"); apply() }
    func apply() {
        server?.stop(); server = nil; trouble = nil
        guard on, let data = m.sync else { return }
        let s = SyncServer(); server = s
        do {
            try s.start(key: PairingCode.key(code), name: "Complete Plan " + data.device,
                ready: { [weak self] _ in Task { @MainActor in self?.trouble = nil } },
                failed: { [weak self] e in Task { @MainActor in self?.failed(e, s) } },
                answer: { msg, reply in Task { @MainActor in
                    do {
                        let r = try data.merge(msg.records)
                        self.m.reload(after: r.changed); self.last = Date(); self.box.set(self.last, forKey: "SyncLast")
                        reply(SyncMessage(records: r.reply))
                    } catch { self.trouble = "The iPhone's changes could not be saved. \(error.localizedDescription)"; reply(nil) }
                } })
        } catch { failed(error, s) }
    }
    private func failed(_ e: Error, _ s: SyncServer) {
        guard server === s else { return }
        trouble = "Syncing isn't available right now. Check Wi-Fi, and that Complete Plan is allowed in System Settings → Privacy & Security → Local Network. (\(e.localizedDescription))"
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in if let self, self.server === s, self.trouble != nil { self.apply() } }
    }
}

struct PhoneSection: View {
    @ObservedObject private var s = MacSync.shared
    var body: some View {
        Section("iPhone") {
            Toggle("Sync with my iPhone over Wi-Fi", isOn: Binding(get: { s.on }, set: { s.set($0) }))
            if s.on {
                HStack { Text("Pairing code"); Spacer(); Text(s.code).font(.title3.weight(.semibold).monospaced()).textSelection(.enabled); Button("New code") { s.newCode() } }
                Text("Type it once in the iPhone app, under Settings. A new code disconnects a phone that used the old one.").font(.caption).foregroundColor(.secondary)
                HStack { Text("Last synced"); Spacer(); Text(s.last.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Not yet").foregroundColor(.secondary) }
                if let t = s.trouble { Label(t, systemImage: "exclamationmark.triangle").font(.caption) }
            }
            Text("Goes straight between the two devices, encrypted. It works when both are on the same Wi-Fi, this Mac is awake and this app is running.").font(.caption).foregroundColor(.secondary)
        }
    }
}
