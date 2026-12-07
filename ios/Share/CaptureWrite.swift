import Foundation

/// A shared link as a CAPTURE (5.99.0, ADR-292, INV-45; `api/ingest.md` §The
/// capture inbox): one create on `captures/{id}`, which `fn_file_capture` files
/// as `documents/{id}` in the background through `fn_ingest_url`'s own code —
/// so the sheet's *Added* waits on the write, never on a function's cold start.
///
/// The body is the browser extension's `commitCaptures`, byte for byte: the
/// absence asserted by the server, `created_at` the request time. Foundation
/// only, so RunnerTests compiles it beside the extension.
enum CaptureWrite {
    /// A v4 UUID in lowercase: the only id form the rules take, and the id the
    /// capture's document will have.
    static func mintId() -> String {
        UUID().uuidString.lowercased()
    }

    /// The uid a Firebase ID token names (`user_id`, else `sub`) — read from the
    /// token the write is signed with, as the extension's `uidOf` reads it.
    /// Nil for anything that is not a readable JWT; the caller then takes the
    /// endpoint.
    static func uid(fromToken token: String) -> String? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        var b64 = parts[1].replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        let uid = (claims["user_id"] as? String) ?? (claims["sub"] as? String)
        return (uid?.isEmpty ?? true) ? nil : uid
    }

    /// The commit's body for one link. [tagIds] ride as `tag_ids` only when
    /// some are chosen: an absent optional key is left out, never null. So do
    /// [weight]'s `source_priority` and `include_in_next_letter` (5.101.0).
    static func linkCommit(id: String, uid: String, url: String, type: String,
                           tagIds: [String],
                           weight: AddWeight = AddWeight()) -> [String: Any] {
        func str(_ v: String) -> [String: Any] { ["stringValue": v] }
        var fields: [String: Any] = [
            "user_id": str(uid),
            "status": str("pending"),
            "kind": str("link"),
            "url": str(url),
            "type": str(type),
        ]
        if !tagIds.isEmpty {
            fields["tag_ids"] = ["arrayValue": ["values": tagIds.map(str)]]
        }
        fields.merge(weight.captureFields) { _, chosen in chosen }
        return [
            "writes": [[
                "update": [
                    "name": "projects/noteletter-7a111/databases/(default)/documents/captures/\(id)",
                    "fields": fields,
                ],
                "currentDocument": ["exists": false],
                "updateTransforms": [
                    ["fieldPath": "created_at", "setToServerValue": "REQUEST_TIME"],
                ],
            ]],
        ]
    }

    /// A playlist stays on `fn_ingest_url`: it is listed before it is filed,
    /// and the count it answers is what the reader is told.
    static func isCaptured(type: String) -> Bool {
        type != "youtube_playlist"
    }

    /// What the endpoints a share sheet's photos or file will call are, woken
    /// with an OPTIONS as it opens (5.99.0, ADR-292 §What stays on the
    /// endpoints). A link wakes nothing: it is written.
    static func wakePaths(imageSet: Bool) -> [String] {
        imageSet
            ? ["fn_create_multi_image_session", "fn_signal_uploads_complete"]
            : ["fn_create_upload_session"]
    }
}

/// Kit §20.4 Priority and pin at add (5.101.0, ADR-294): what one add carries
/// of the priority and the pin, a draft until the card adds. Default and off
/// carry no key at all, so an add left alone is the request it always was.
/// Foundation only, beside [CaptureWrite], so RunnerTests asserts it.
struct AddWeight: Equatable {
    /// Default · Low · Normal · High → no key / 0.2 / 0.5 / 0.8 — the reader's
    /// own values (`screens/reader.md` §Source priority).
    static let choices: [(id: String, label: String, value: Double?)] = [
        ("default", "Default", nil),
        ("low", "Low", 0.2),
        ("normal", "Normal", 0.5),
        ("high", "High", 0.8),
    ]

    var priority = "default"
    var pin = false

    var value: Double? {
        Self.choices.first { $0.id == priority }?.value ?? nil
    }

    /// The endpoints' keys (`fn_ingest_url`, `fn_create_upload_session`,
    /// `fn_create_multi_image_session`), each only when chosen.
    func adding(to body: [String: Any]) -> [String: Any] {
        var out = body
        if let value { out["sourcePriority"] = value }
        if pin { out["includeInNextLetter"] = true }
        return out
    }

    /// The capture inbox's fields, as the extension's `commitCaptures` writes
    /// them.
    var captureFields: [String: Any] {
        var out: [String: Any] = [:]
        if let value { out["source_priority"] = ["doubleValue": value] }
        if pin { out["include_in_next_letter"] = ["booleanValue": true] }
        return out
    }
}
