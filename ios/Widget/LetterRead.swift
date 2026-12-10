import Foundation

/// What the home-screen widget draws, read from Firestore REST (5.100.0,
/// ADR-293; screens/widget.md §Data). Pure: no Firebase, no network — the
/// featured rule, the decoding and the figures live here so the Runner unit
/// bundle can hold them to the spec (WidgetLetterReadTests).

/// One passage of the letter, as the build's outline lists it (`contents`).
struct WidgetPassage: Codable, Equatable {
    let title: String
    let source: String
    let documentId: String
    let chunkId: String

    /// The reader at this passage (INV-21's link; screens/widget.md §Deep links).
    var link: URL? {
        var c = URLComponents()
        c.scheme = "noteletter"
        c.host = "app"
        c.path = "/reader/\(documentId)"
        c.queryItems = [URLQueryItem(name: "p", value: chunkId)]
        return c.url
    }

    /// The source line, dropped when it repeats the title, as the letter drops it.
    var sourceLine: String? {
        let a = title.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
        let b = source.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
        return a == b || b.isEmpty ? nil : source
    }
}

/// The featured letter, reduced to what the widget draws.
struct WidgetLetter: Codable, Equatable {
    let id: String
    let subject: String
    let generatedAt: Date?
    let letterNo: Int?
    let lede: String?
    let contents: [WidgetPassage]?
    let chunkCount: Int?
    let hasScript: Bool
    /// `reading_minutes` (5.109.0, ADR-302): the time the build counted on the
    /// letter, a whole number above 0; nil on a letter built before it.
    var readingMinutes: Int? = nil

    /// `letterTitle` (web, Flutter): the subject after *Your NoteLetter —*,
    /// else the whole subject.
    var title: String {
        let parts = subject.components(separatedBy: " — ")
        let rest = parts.count > 1 ? parts.dropFirst().joined(separator: " — ") : ""
        return rest.isEmpty ? subject : rest
    }

    /// `{n} passages · ~{m} min`, `n` counting `contents`, else `chunk_ids`;
    /// none with neither (ADR-109). `m` is `letterMinutes`: the record's
    /// `reading_minutes`, else a minute a passage (ADR-299; `n + 1` until
    /// 5.106.0).
    var figure: String? {
        guard let n = contents?.count ?? chunkCount else { return nil }
        return "\(n) \(n == 1 ? "passage" : "passages") · ~\(readingMinutes ?? n) min"
    }

    /// `The letter · No. {n}` — `No.` absent when the number is.
    var kicker: String {
        letterNo.map { "The letter · No. \($0)" } ?? "The letter"
    }
}

/// What one read answered.
struct WidgetSnapshot: Codable, Equatable {
    /// The featured letter, or nil: none yet.
    let letter: WidgetLetter?
    /// The reader's `readAloud`.
    let readAloud: Bool
    /// When to reload after the next delivery, if delivery is scheduled.
    let nextDelivery: Date?

    /// Listen is offered: the switch AND the script (screens/letters.md §Listen).
    var offersListen: Bool { readAloud && (letter?.hasScript ?? false) }
}

enum WidgetLinks {
    static let search = URL(string: "noteletter://app/search")!
    static let latest = URL(string: "noteletter://app/letters/latest")!
    static let listen = URL(string: "noteletter://app/letters/latest?listen=1")!
    static let app = URL(string: "noteletter://app/")!
}

enum LetterRead {
    /// The fields the widget reads — never `html_body`.
    static let projection = [
        "subject", "generated_at", "status", "kind", "chunk_ids",
        "letter_no", "lede", "contents", "narration_text", "reading_minutes",
    ]

    /// The `:runQuery` body: the reader's newest ten (INV-09's index).
    static func query(uid: String) -> [String: Any] {
        [
            "structuredQuery": [
                "from": [["collectionId": "newsletters"]],
                "where": ["fieldFilter": [
                    "field": ["fieldPath": "user_id"],
                    "op": "EQUAL",
                    "value": ["stringValue": uid],
                ]],
                "orderBy": [["field": ["fieldPath": "generated_at"], "direction": "DESCENDING"]],
                "select": ["fields": projection.map { ["fieldPath": $0] }],
                "limit": 10,
            ] as [String: Any],
        ]
    }

    /// A Firestore REST value as a plain one: strings, numbers, booleans,
    /// timestamps (as `Date`), arrays and maps; `nullValue` and anything
    /// unknown are nil.
    static func plain(_ value: Any?) -> Any? {
        guard let v = value as? [String: Any] else { return nil }
        if let s = v["stringValue"] as? String { return s }
        if let i = v["integerValue"] as? String { return Int(i) }
        if let i = v["integerValue"] as? Int { return i }
        if let d = v["doubleValue"] as? Double { return d }
        if let b = v["booleanValue"] as? Bool { return b }
        if let t = v["timestampValue"] as? String { return timestamp(t) }
        if let a = v["arrayValue"] as? [String: Any] {
            return ((a["values"] as? [Any]) ?? []).map { plain($0) as Any }
        }
        if let m = v["mapValue"] as? [String: Any] {
            return fields(m["fields"])
        }
        return nil
    }

    static func fields(_ raw: Any?) -> [String: Any] {
        guard let f = raw as? [String: Any] else { return [:] }
        var out: [String: Any] = [:]
        for (k, v) in f { if let p = plain(v) { out[k] = p } }
        return out
    }

    static func timestamp(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    /// The rows of a `:runQuery` answer, newest first, as (id, fields). A
    /// body that is not a runQuery answer is nil — a failed read, never an
    /// empty one (INV-24).
    static func rows(from answer: Any) -> [(String, [String: Any])]? {
        guard let list = answer as? [[String: Any]] else { return nil }
        var out: [(String, [String: Any])] = []
        for item in list {
            if item["error"] != nil { return nil }
            guard let doc = item["document"] as? [String: Any] else { continue }
            let name = (doc["name"] as? String) ?? ""
            out.append((String(name.split(separator: "/").last ?? ""), fields(doc["fields"])))
        }
        return out
    }

    /// **The featured letter** (screens/widget.md §Data): the newest record
    /// whose `kind` is not `scripture`, whose `status` is neither `empty` nor
    /// `error`, and whose `subject` is a non-empty string.
    static func featured(_ rows: [(String, [String: Any])]) -> WidgetLetter? {
        for (id, f) in rows {
            if (f["kind"] as? String) == "scripture" { continue }
            let status = (f["status"] as? String) ?? ""
            if status == "empty" || status == "error" { continue }
            guard let subject = f["subject"] as? String,
                  !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            let contents = (f["contents"] as? [Any])?.compactMap { item -> WidgetPassage? in
                guard let m = item as? [String: Any],
                      let doc = m["document_id"] as? String, let chunk = m["chunk_id"] as? String
                else { return nil }
                let source = (m["source"] as? String) ?? ""
                let title = (m["title"] as? String) ?? source
                return WidgetPassage(title: title, source: source, documentId: doc, chunkId: chunk)
            }
            let lede = (f["lede"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let script = (f["narration_text"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return WidgetLetter(
                id: id,
                subject: subject,
                generatedAt: f["generated_at"] as? Date,
                letterNo: f["letter_no"] as? Int,
                lede: lede,
                contents: contents,
                chunkCount: (f["chunk_ids"] as? [Any])?.count,
                hasScript: !script.isEmpty,
                readingMinutes: (f["reading_minutes"] as? Int).flatMap { $0 > 0 ? $0 : nil }
            )
        }
        return nil
    }

    /// The settings document's `readAloud` and when the next letter is due:
    /// `deliveryTime` (`HH:MM`) in `timezone` (UTC when none is stored, as
    /// the build reads it), only while `enabled`.
    static func settings(_ doc: Any?, now: Date) -> (readAloud: Bool, next: Date?) {
        let f = fields((doc as? [String: Any])?["fields"])
        let readAloud = (f["readAloud"] as? Bool) == true
        guard (f["enabled"] as? Bool) == true else { return (readAloud, nil) }
        let time = (f["deliveryTime"] as? String) ?? "07:00"
        let zone = TimeZone(identifier: (f["timezone"] as? String) ?? "") ?? TimeZone(identifier: "UTC")!
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return (readAloud, nil) }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        let next = cal.nextDate(after: now, matching: DateComponents(hour: parts[0], minute: parts[1]),
                                matchingPolicy: .nextTime)
        return (readAloud, next)
    }

    /// When the timeline ends: in an hour, or a few minutes after the next
    /// delivery when that comes sooner (screens/widget.md §Reloads).
    static func reloadDate(now: Date, nextDelivery: Date?) -> Date {
        let hour = now.addingTimeInterval(3600)
        guard let d = nextDelivery?.addingTimeInterval(5 * 60), d > now else { return hour }
        return min(hour, d)
    }

    /// The day at the kicker's right: *This morning* when built today on the
    /// device, else the short date (`Dec 3`).
    static func day(_ at: Date?, now: Date, calendar: Calendar = .current) -> String? {
        guard let at else { return nil }
        if calendar.isDate(at, inSameDayAs: now) { return "This morning" }
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMM d"
        return f.string(from: at)
    }
}
