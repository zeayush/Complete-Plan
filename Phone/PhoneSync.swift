import Network
import SwiftUI

/// The phone's half of syncing: finds the Mac on this Wi-Fi, swaps changes once, and stops.
@MainActor
final class PhoneSync: ObservableObject {
    enum State: Equatable { case idle, working, failed(String) }
    static let shared = PhoneSync()
    private let m = Model.shared, box = UserDefaults.standard
    @Published private(set) var state = State.idle
    @Published private(set) var last: Date?
    @Published private(set) var paired: Bool
    private var browser: NWBrowser?, run = 0, again = false, soon: DispatchWorkItem?, waiting: [CheckedContinuation<Void, Never>] = []
    private init() { last = box.object(forKey: "SyncLast") as? Date; paired = box.data(forKey: "SyncKey") != nil }

    func pair(_ code: String) {
        box.set(PairingCode.key(code), forKey: "SyncKey"); box.removeObject(forKey: "SyncLast"); last = nil; paired = true; sync()
    }
    func forget() { stop(.idle); box.removeObject(forKey: "SyncKey"); box.removeObject(forKey: "SyncLast"); last = nil; paired = false }

    /// A moment after the last change, so typing doesn't sync on every letter.
    func syncSoon() {
        soon?.cancel()
        let w = DispatchWorkItem { Task { @MainActor in PhoneSync.shared.sync() } }
        soon = w; DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: w)
    }
    func syncAndWait() async { guard paired else { return }; await withCheckedContinuation { waiting.append($0); sync() } }
    func sync() {
        guard let key = box.data(forKey: "SyncKey"), let data = m.sync else { return stop(state) }
        if state == .working { again = true; return }
        soon?.cancel(); state = .working; run += 1; let me = run
        let b = NWBrowser(for: .bonjour(type: SyncLink.service, domain: nil), using: NWParameters()); browser = b
        var tried = Set<NWEndpoint>(), queue: [NWEndpoint] = [], busy = false, problem: String?
        func next() {
            guard run == me, !busy, let e = queue.first else { return }
            queue.removeFirst(); busy = true; let began = Date()
            SyncClient.sync(data, to: e, key: key) { r in Task { @MainActor in
                busy = false; guard self.run == me else { return }
                switch r {
                case .success(let changed):
                    self.last = Date(); self.box.set(self.last, forKey: "SyncLast"); self.stop(.idle); self.m.reload(after: changed)
                case .failure(let e):
                    #if DEBUG
                    print("sync failed after \(Date().timeIntervalSince(began)) s: \(e)")
                    #endif
                    if case NWError.tls = e { problem = "Found your Mac, but the code didn't match. Disconnect, then type the code shown in Settings on the Mac." }
                    else { problem = "Found your Mac, but it didn't answer. Check that Complete Plan is open on it, then try again." }
                    next()
                }
            } }
        }
        b.browseResultsChangedHandler = { found, _ in Task { @MainActor in
            for r in found where tried.insert(r.endpoint).inserted { queue.append(r.endpoint) }
            next()
        } }
        b.stateUpdateHandler = { s in if case .waiting = s { Task { @MainActor in problem = "The iPhone isn't allowed to look for your Mac. Turn on Local Network for Complete Plan in the iPhone's Settings." } } }
        b.start(queue: .main)
        Task { @MainActor in
            for _ in 0..<40 { try? await Task.sleep(nanoseconds: 200_000_000); if self.run != me || self.state != .working { return }; if problem != nil && !busy && queue.isEmpty { break } }
            while busy && self.run == me { try? await Task.sleep(nanoseconds: 100_000_000) }
            if self.run == me, self.state == .working { self.stop(.failed(problem ?? "Your Mac wasn't found. It needs to be awake, on this Wi-Fi, with Complete Plan open.")) }
        }
    }
    private func stop(_ s: State) {
        run += 1; browser?.cancel(); browser = nil; state = s
        waiting.forEach { $0.resume() }; waiting = []
        if again { again = false; if s == .idle, paired { syncSoon() } }
    }
}
