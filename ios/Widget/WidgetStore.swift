import FirebaseAuth
import FirebaseCore
import Foundation

/// The widget's reads (5.100.0, ADR-293; screens/widget.md §Data): the
/// reader's own ID token from the session the app shares with its extensions
/// (the keychain group, F-122), two Firestore REST reads, and an App Group
/// cache so a failed read keeps the last letter drawn (§States).
enum WidgetStore {
    static let keychainGroup = "3SA8A2JP3T.xp.NoteLetter.Flutter.shared"
    private static let cacheKey = "nl.widget.snapshot"

    /// What a read came to.
    enum Outcome {
        case signedOut
        /// DEBUG, and the app beside it is not on the emulator: refuse, as
        /// the share extension does (umbrella law 1).
        case refused
        case read(WidgetSnapshot)
        /// The read failed; the last snapshot drawn, if there was one.
        case failed(WidgetSnapshot?)
    }

    private static var configured = false

    /// Firebase once per process: the shared keychain group BEFORE anything
    /// reads `Auth.auth()`, and the emulator when a debug app asked for it.
    static func configure() {
        guard !configured else { return }
        configured = true
        FontLoader.registerBundledFonts()
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        EmulatorConfig.activateAuthAndFunctions()
        do {
            try Auth.auth().useUserAccessGroup(keychainGroup)
        } catch {
            // The widget then sees no session and says "Sign in".
            print("NoteLetter (widget): shared keychain group unavailable — \(error)")
        }
    }

    static func load(now: Date = Date()) async -> Outcome {
        configure()
        if EmulatorConfig.refusesProd { return .refused }
        guard let user = Auth.auth().currentUser else {
            clearCache()
            return .signedOut
        }
        do {
            let token = try await user.getIDToken()
            async let settingsDoc = get("users/\(user.uid)/settings/newsletter", token: token)
            async let answer = post(":runQuery", body: LetterRead.query(uid: user.uid), token: token)
            let (doc, rowsAnswer) = try await (settingsDoc, answer)
            guard let rows = LetterRead.rows(from: rowsAnswer as Any) else {
                return .failed(cached(for: user.uid))
            }
            let s = LetterRead.settings(doc, now: now)
            let snap = WidgetSnapshot(letter: LetterRead.featured(rows), readAloud: s.readAloud,
                                      nextDelivery: s.next)
            store(snap, uid: user.uid)
            return .read(snap)
        } catch {
            print("NoteLetter (widget): the letter read failed — \(error)")
            return .failed(cached(for: user.uid))
        }
    }

    // ── REST ─────────────────────────────────────────────────────────────

    private struct HTTPFailure: Error { let status: Int }

    /// A document GET. A settings document that does not exist (404) is the
    /// defaults — `readAloud` off, nothing scheduled — not a failure.
    private static func get(_ path: String, token: String) async throws -> Any? {
        guard let url = URL(string: "\(EmulatorConfig.firestoreBase)/\(path)") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 { return nil }
        guard (200..<300).contains(status) else { throw HTTPFailure(status: status) }
        return try JSONSerialization.jsonObject(with: data)
    }

    private static func post(_ suffix: String, body: [String: Any], token: String) async throws -> Any {
        guard let url = URL(string: "\(EmulatorConfig.firestoreBase)\(suffix)") else {
            throw HTTPFailure(status: 0)
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw HTTPFailure(status: status) }
        return try JSONSerialization.jsonObject(with: data)
    }

    // ── The App Group cache ──────────────────────────────────────────────

    private struct Cached: Codable {
        let uid: String
        let snapshot: WidgetSnapshot
    }

    private static var defaults: UserDefaults? { UserDefaults(suiteName: EmulatorConfig.appGroup) }

    private static func store(_ snap: WidgetSnapshot, uid: String) {
        if let data = try? JSONEncoder().encode(Cached(uid: uid, snapshot: snap)) {
            defaults?.set(data, forKey: cacheKey)
        }
    }

    /// The last letter drawn — only ever this reader's.
    private static func cached(for uid: String) -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: cacheKey),
              let c = try? JSONDecoder().decode(Cached.self, from: data), c.uid == uid else { return nil }
        return c.snapshot
    }

    private static func clearCache() {
        defaults?.removeObject(forKey: cacheKey)
    }
}
