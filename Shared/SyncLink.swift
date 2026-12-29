import CommonCrypto
import Foundation
import Network

/// The code typed once on the phone. Twelve letters and digits, without the ones that look alike.
enum PairingCode {
    private static let letters = Array("ABCDEFGHJKMNPQRSTVWXYZ23456789")
    static func new() -> String { var g = SystemRandomNumberGenerator(); return (0..<3).map { _ in String((0..<4).map { _ in letters.randomElement(using: &g)! }) }.joined(separator: "-") }
    static func complete(_ code: String) -> Bool { code.uppercased().filter { letters.contains($0) }.count == 12 }
    /// Slow on purpose, so a recorded connection can't be used to guess the code.
    static func key(_ code: String) -> Data {
        let clean = code.uppercased().filter { letters.contains($0) }, salt = Array("complete-plan-sync-1".utf8)
        var out = [UInt8](repeating: 0, count: 32)
        CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), clean, clean.utf8.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 300_000, &out, out.count)
        return Data(out)
    }
}

/// An encrypted connection that only opens when both sides hold the same pairing key.
enum SyncLink {
    static let service = "_completeplan._tcp", limit = 20_000_000
    struct Failure: LocalizedError { let errorDescription: String? }
    static func parameters(_ key: Data) -> NWParameters {
        let tls = NWProtocolTLS.Options(), o = tls.securityProtocolOptions
        let dd = { (d: Data) in d.withUnsafeBytes { DispatchData(bytes: $0) } as __DispatchData }
        sec_protocol_options_add_pre_shared_key(o, dd(key), dd(Data("complete-plan".utf8)))
        sec_protocol_options_append_tls_ciphersuite(o, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        sec_protocol_options_set_min_tls_protocol_version(o, .TLSv12); sec_protocol_options_set_max_tls_protocol_version(o, .TLSv12)
        let tcp = NWProtocolTCP.Options(); tcp.connectionTimeout = 6
        return NWParameters(tls: tls, tcp: tcp)
    }
    static func send(_ c: NWConnection, _ d: Data, _ then: @escaping (Error?) -> Void) {
        var n = UInt32(d.count).bigEndian
        c.send(content: Data(bytes: &n, count: 4) + d, completion: .contentProcessed { then($0) })
    }
    static func receive(_ c: NWConnection, _ then: @escaping (Result<Data, Error>) -> Void) {
        c.receive(minimumIncompleteLength: 4, maximumLength: 4) { d, _, _, e in
            guard let d, d.count == 4 else { return then(.failure(e ?? Failure(errorDescription: "The connection closed early."))) }
            let n = d.reduce(0) { $0 << 8 | Int($1) }
            guard n > 0, n <= limit else { return then(.failure(Failure(errorDescription: "The other device sent something unexpected."))) }
            c.receive(minimumIncompleteLength: n, maximumLength: n) { d, _, _, e in
                if let d, d.count == n { then(.success(d)) } else { then(.failure(e ?? Failure(errorDescription: "The connection closed early."))) }
            }
        }
    }
}

/// Runs on the Mac and waits for the phone.
final class SyncServer {
    private var listener: NWListener?
    private var open: [ObjectIdentifier: NWConnection] = [:]
    /// `localOnly` is for tests: it can't be reached from the network and isn't announced.
    func start(key: Data, name: String, localOnly: Bool = false, ready: @escaping (NWEndpoint.Port) -> Void = { _ in }, failed: @escaping (Error) -> Void = { _ in }, answer: @escaping (SyncMessage, @escaping (SyncMessage?) -> Void) -> Void) throws {
        let p = SyncLink.parameters(key)
        if localOnly { p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any) }
        let l = try NWListener(using: p)
        if !localOnly { l.service = NWListener.Service(name: name, type: SyncLink.service) }
        l.stateUpdateHandler = { s in if case .ready = s, let port = l.port { ready(port) } else if case .failed(let e) = s { failed(e) } else if case .waiting(let e) = s { failed(e) } }
        l.newConnectionHandler = { [weak self] c in
            guard let self else { return c.cancel() }
            let id = ObjectIdentifier(c); self.open[id] = c
            let end = { [weak self] in c.cancel(); self?.open[id] = nil }
            c.stateUpdateHandler = { s in if case .failed = s { end() } }
            c.start(queue: .main)
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { end() }
            SyncLink.receive(c) { r in
                guard case .success(let d) = r, let m = try? JSONDecoder().decode(SyncMessage.self, from: d), m.format == 1 else { return end() }
                answer(m) { reply in
                    guard let reply, let out = try? JSONEncoder().encode(reply) else { return end() }
                    SyncLink.send(c, out) { _ in DispatchQueue.main.asyncAfter(deadline: .now() + 1) { end() } }
                }
            }
        }
        l.start(queue: .main); listener = l
    }
    func stop() { listener?.cancel(); listener = nil; open.values.forEach { $0.cancel() }; open = [:] }
}

/// Runs on the phone: one round trip, then done.
enum SyncClient {
    /// Turns a Mac found on the Wi-Fi into its address. Connecting by name would hide a refused code behind endless retries.
    static func address(of e: NWEndpoint, timeout: TimeInterval = 5, done: @escaping (Result<NWEndpoint, Error>) -> Void) {
        let c = NWConnection(to: e, using: .tcp); var over = false
        let finish = { (r: Result<NWEndpoint, Error>) in if !over { over = true; c.cancel(); done(r) } }
        c.stateUpdateHandler = { s in
            switch s {
            case .ready: finish(c.currentPath?.remoteEndpoint.map { .success($0) } ?? .failure(SyncLink.Failure(errorDescription: "The Mac's address wasn't found.")))
            case .failed(let e), .waiting(let e): finish(.failure(e))
            default: break
            }
        }
        c.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish(.failure(SyncLink.Failure(errorDescription: "The Mac didn't answer."))) }
    }
    static func sync(_ data: SyncData, to end: NWEndpoint, key: Data, timeout: TimeInterval = 12, done: @escaping (Result<[Rec], Error>) -> Void) {
        if case .service = end {
            return address(of: end) { r in
                switch r { case .success(let a): sync(data, to: a, key: key, timeout: timeout, done: done); case .failure(let e): done(.failure(e)) }
            }
        }
        let c = NWConnection(to: end, using: SyncLink.parameters(key)); var over = false
        let finish = { (r: Result<[Rec], Error>) in if !over { over = true; c.cancel(); done(r) } }
        do {
            let sent = try data.all(), out = try JSONEncoder().encode(SyncMessage(records: sent))
            c.stateUpdateHandler = { s in
                switch s {
                case .ready:
                    SyncLink.send(c, out) { if let e = $0 { finish(.failure(e)) } }
                    SyncLink.receive(c) { r in finish(Result { try data.finish(sent: sent, reply: JSONDecoder().decode(SyncMessage.self, from: r.get()).records) }) }
                case .failed(let e), .waiting(let e): finish(.failure(e))
                default: break
                }
            }
            c.start(queue: .main)
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish(.failure(SyncLink.Failure(errorDescription: "The Mac didn't answer."))) }
        } catch { finish(.failure(error)) }
    }
}
