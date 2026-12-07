import XCTest

/// F-212 (5.99.0, ADR-292, INV-45): the iOS share extension writes a shared
/// link to `captures/{id}` — the browser extension's `commitCaptures` body,
/// byte for byte — and the rules take a lowercase v4 UUID only.
final class CaptureWriteTests: XCTestCase {
    private func jwt(_ claims: [String: Any]) -> String {
        let payload = try! JSONSerialization.data(withJSONObject: claims)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "h.\(payload).s"
    }

    func testTheIdIsALowercaseV4UUID() {
        let id = CaptureWrite.mintId()
        XCTAssertNotNil(id.range(
            of: #"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"#,
            options: .regularExpression), id)
        XCTAssertNotEqual(id, CaptureWrite.mintId())
    }

    func testTheUidIsTheTokensOwn() {
        XCTAssertEqual(CaptureWrite.uid(fromToken: jwt(["user_id": "u-1", "sub": "x"])), "u-1")
        XCTAssertEqual(CaptureWrite.uid(fromToken: jwt(["sub": "u-2"])), "u-2")
        XCTAssertNil(CaptureWrite.uid(fromToken: "not-a-jwt"))
        XCTAssertNil(CaptureWrite.uid(fromToken: jwt(["user_id": ""])))
    }

    func testTheCommitIsTheExtensionsBody() throws {
        let body = CaptureWrite.linkCommit(id: "abc", uid: "u-1", url: "https://example.com/a",
                                           type: "article", tagIds: [])
        let writes = try XCTUnwrap(body["writes"] as? [[String: Any]])
        XCTAssertEqual(writes.count, 1)
        let w = writes[0]
        let update = try XCTUnwrap(w["update"] as? [String: Any])
        XCTAssertEqual(update["name"] as? String,
                       "projects/noteletter-7a111/databases/(default)/documents/captures/abc")
        let fields = try XCTUnwrap(update["fields"] as? [String: [String: Any]])
        XCTAssertEqual(Set(fields.keys), ["user_id", "status", "kind", "url", "type"],
                       "no tag_ids key when none is chosen")
        XCTAssertEqual(fields["user_id"]?["stringValue"] as? String, "u-1")
        XCTAssertEqual(fields["status"]?["stringValue"] as? String, "pending")
        XCTAssertEqual(fields["kind"]?["stringValue"] as? String, "link")
        XCTAssertEqual(fields["url"]?["stringValue"] as? String, "https://example.com/a")
        XCTAssertEqual(fields["type"]?["stringValue"] as? String, "article")
        XCTAssertEqual((w["currentDocument"] as? [String: Bool])?["exists"], false)
        let transforms = try XCTUnwrap(w["updateTransforms"] as? [[String: String]])
        XCTAssertEqual(transforms, [["fieldPath": "created_at", "setToServerValue": "REQUEST_TIME"]])
    }

    func testChosenShelvesRideAsTagIds() throws {
        let body = CaptureWrite.linkCommit(id: "abc", uid: "u-1", url: "https://example.com",
                                           type: "article", tagIds: ["a", "b"])
        let w = try XCTUnwrap((body["writes"] as? [[String: Any]])?.first)
        let fields = try XCTUnwrap((w["update"] as? [String: Any])?["fields"] as? [String: Any])
        let values = try XCTUnwrap(((fields["tag_ids"] as? [String: Any])?["arrayValue"]
                                    as? [String: Any])?["values"] as? [[String: String]])
        XCTAssertEqual(values, [["stringValue": "a"], ["stringValue": "b"]])
    }

    func testAPlaylistStaysOnTheEndpoint() {
        XCTAssertFalse(CaptureWrite.isCaptured(type: "youtube_playlist"))
        for type in ["article", "youtube", "instagram", "tiktok", "podcast", "social_video"] {
            XCTAssertTrue(CaptureWrite.isCaptured(type: type), type)
        }
    }

    func testWhatASheetWakes() {
        XCTAssertEqual(CaptureWrite.wakePaths(imageSet: true),
                       ["fn_create_multi_image_session", "fn_signal_uploads_complete"])
        XCTAssertEqual(CaptureWrite.wakePaths(imageSet: false), ["fn_create_upload_session"])
    }

    // Kit §20.4 (5.101.0, ADR-294): the priority and the pin ride the capture as
    // the extension writes them, and nothing at their defaults.
    func testPriorityAndPinRideTheCapture() throws {
        let body = CaptureWrite.linkCommit(id: "abc", uid: "u-1", url: "https://example.com",
                                           type: "article", tagIds: [],
                                           weight: AddWeight(priority: "high", pin: true))
        let w = try XCTUnwrap((body["writes"] as? [[String: Any]])?.first)
        let fields = try XCTUnwrap((w["update"] as? [String: Any])?["fields"] as? [String: Any])
        XCTAssertEqual((fields["source_priority"] as? [String: Double])?["doubleValue"], 0.8)
        XCTAssertEqual((fields["include_in_next_letter"] as? [String: Bool])?["booleanValue"], true)
    }

    func testTheEndpointsTakeTheReadersValuesAndNothingAtDefault() {
        XCTAssertTrue(AddWeight().adding(to: [:]).isEmpty)
        XCTAssertTrue(AddWeight().captureFields.isEmpty)
        for (id, v) in [("low", 0.2), ("normal", 0.5), ("high", 0.8)] {
            XCTAssertEqual(AddWeight(priority: id).adding(to: [:])["sourcePriority"] as? Double, v, id)
        }
        let pinned = AddWeight(pin: true).adding(to: ["url": "u"])
        XCTAssertEqual(pinned["includeInNextLetter"] as? Bool, true)
        XCTAssertNil(pinned["sourcePriority"], "Default sends no key")
    }
}
