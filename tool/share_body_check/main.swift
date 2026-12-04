// tool/share_body_check.sh — what the Share extension sends (F-197).

import Foundation

func expect(_ ok: Bool, _ what: String) {
    if !ok { print("FAIL: \(what)"); exit(1) }
    print("ok: \(what)")
}

@MainActor func run() async {
    let vm = UploadViewModel()
    let item = UploadItem(data: Data([1, 2, 3]), filename: "a.pdf", mimeType: "application/pdf")

    _ = await vm.uploadSingleFile(item, tagIds: [])
    let plain = APIClient.sent.last!
    expect(plain.path == "fn_create_upload_session", "a single file opens fn_create_upload_session")
    expect(plain.body["origin"] as? String == "share_sheet", "it says where it came from: origin share_sheet")
    expect(plain.body["filename"] as? String == "a.pdf" && plain.body["mimeType"] as? String == "application/pdf"
           && plain.body["size"] as? Int == 3, "filename, mimeType and size as before")
    expect(plain.body["tagIds"] == nil, "no shelves chosen: no tagIds key")
    expect(Set(plain.body.keys) == ["filename", "mimeType", "size", "origin"], "a closed key set")

    _ = await vm.uploadSingleFile(item, tagIds: ["t1"])
    let shelved = APIClient.sent.last!
    expect(shelved.body["origin"] as? String == "share_sheet", "with shelves: origin still sent")
    expect(shelved.body["tagIds"] as? [String] == ["t1"], "with shelves: tagIds beside it")

    _ = await vm.uploadImageSet([item], title: nil, tagIds: [])
    let set = APIClient.sent.last!
    expect(set.path == "fn_create_multi_image_session", "an image set opens fn_create_multi_image_session")
    expect(set.body["origin"] == nil, "an image set carries no origin, by contract")

    // A link is a capture first (5.99.0, ADR-292, F-212).
    func jwt(_ claims: [String: Any]) -> String {
        let json = try! JSONSerialization.data(withJSONObject: claims)
        let b64 = json.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return "e30.\(b64).sig"
    }
    APIClient.token = jwt(["user_id": "u-1"])
    let before = APIClient.sent.count
    let answer = await vm.ingestUrl("example.com/a", type: "article", tagIds: ["t1"])
    expect(APIClient.commits.count == 1, "a link is one commit")
    expect(APIClient.sent.count == before, "a landed capture calls no endpoint")
    let write = ((APIClient.commits.last!["writes"] as? [[String: Any]]) ?? []).first ?? [:]
    let update = write["update"] as? [String: Any] ?? [:]
    let name = update["name"] as? String ?? ""
    let id = String(name.split(separator: "/").last ?? "")
    expect(name.hasPrefix("projects/noteletter-7a111/databases/(default)/documents/captures/"),
           "written to captures/{id}")
    expect(answer?["docId"] as? String == id, "the answer is the document it will be filed as")
    let fields = update["fields"] as? [String: Any] ?? [:]
    func str(_ k: String) -> String? { (fields[k] as? [String: Any])?["stringValue"] as? String }
    expect(str("user_id") == "u-1", "the uid is the token's own")
    expect(str("url") == "https://example.com/a", "the url as normalized")
    expect(str("type") == "article" && str("kind") == "link" && str("status") == "pending",
           "type, kind link, status pending")
    expect((write["currentDocument"] as? [String: Any])?["exists"] as? Bool == false,
           "the absence asserted by the server")
    expect(fields["tag_ids"] != nil, "chosen shelves ride as tag_ids")

    APIClient.commitLands = false
    _ = await vm.ingestUrl("example.com/b", type: "article", tagIds: [])
    expect(APIClient.commits.count == 2 && APIClient.sent.last?.path == "fn_ingest_url",
           "a rules 403 sends the same link to fn_ingest_url (5.99.1)")
    expect(APIClient.sent.last?.body["url"] as? String == "example.com/b", "with the link as shared")
    APIClient.commitLands = true

    _ = await vm.ingestUrl("https://www.youtube.com/playlist?list=PL1", type: "youtube_playlist", tagIds: [])
    expect(APIClient.commits.count == 2 && APIClient.sent.last?.path == "fn_ingest_url",
           "a playlist stays on fn_ingest_url")

    APIClient.token = "not-a-jwt"
    _ = await vm.ingestUrl("example.com/c", type: "article", tagIds: [])
    expect(APIClient.commits.count == 2 && APIClient.sent.last?.path == "fn_ingest_url",
           "no readable uid: fn_ingest_url")
}

await run()
print("PASS")
