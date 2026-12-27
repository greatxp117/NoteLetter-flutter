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

    // A link files once however often it is pressed (INV-45, F-271): the write
    // landed, its answer was lost, and the reader pressed again.
    func sentId() -> String {
        let write = (APIClient.commits.last!["writes"] as? [[String: Any]])?.first
        return String(((write?["update"] as? [String: Any])?["name"] as? String ?? "").split(separator: "/").last ?? "")
    }
    APIClient.answerLost = true
    let lost = await vm.ingestUrl("example.com/once", type: "article", tagIds: [])
    let first = sentId()
    expect(lost == nil && vm.errorMessage != nil, "a lost answer is said, not taken for a save")
    APIClient.answerLost = false
    APIClient.commitLands = false
    APIClient.landed = true
    let calls = APIClient.sent.count
    let again = await vm.ingestUrl("example.com/once", type: "article", tagIds: [])
    expect(sentId() == first && !first.isEmpty, "pressed again, the same link sends the same id")
    expect(APIClient.asked.last == first && again?["docId"] as? String == first && APIClient.sent.count == calls,
           "refused because it is there: it landed, and fn_ingest_url is not called")
    APIClient.landed = false
    APIClient.commitLands = true
    _ = await vm.ingestUrl("example.com/another", type: "article", tagIds: [])
    expect(sentId() != first, "another link has an id of its own")

    // Kit §20.4 (5.101.0, ADR-294): the priority and the pin, each only when
    // chosen — on the endpoints as sourcePriority / includeInNextLetter, on
    // the capture as source_priority / include_in_next_letter.
    expect(plain.body["sourcePriority"] == nil && plain.body["includeInNextLetter"] == nil,
           "Default and off: neither key")
    let weighed = AddWeight(priority: "high", pin: true)
    _ = await vm.uploadSingleFile(item, tagIds: [], weight: weighed)
    expect(APIClient.sent.last!.body["sourcePriority"] as? Double == 0.8
           && APIClient.sent.last!.body["includeInNextLetter"] as? Bool == true,
           "a file carries sourcePriority 0.8 and includeInNextLetter")
    _ = await vm.uploadImageSet([item], title: nil, tagIds: [], weight: AddWeight(priority: "low"))
    expect(APIClient.sent.last!.body["sourcePriority"] as? Double == 0.2
           && APIClient.sent.last!.body["includeInNextLetter"] == nil,
           "an image set carries sourcePriority 0.2, and no pin key unticked")
    let commits = APIClient.commits.count
    _ = await vm.ingestUrl("example.com/w", type: "article", tagIds: [], weight: weighed)
    let wf = ((((APIClient.commits.last!["writes"] as? [[String: Any]])?.first)?["update"]
               as? [String: Any])?["fields"] as? [String: Any]) ?? [:]
    expect(APIClient.commits.count == commits + 1
           && (wf["source_priority"] as? [String: Any])?["doubleValue"] as? Double == 0.8
           && (wf["include_in_next_letter"] as? [String: Any])?["booleanValue"] as? Bool == true,
           "a captured link carries source_priority and include_in_next_letter")
    APIClient.commitLands = false
    _ = await vm.ingestUrl("example.com/x", type: "article", tagIds: [], weight: weighed)
    expect(APIClient.sent.last?.path == "fn_ingest_url"
           && APIClient.sent.last?.body["sourcePriority"] as? Double == 0.8
           && APIClient.sent.last?.body["includeInNextLetter"] as? Bool == true,
           "refused by the rules, fn_ingest_url carries both")
    APIClient.commitLands = true

    let written = APIClient.commits.count
    _ = await vm.ingestUrl("https://www.youtube.com/playlist?list=PL1", type: "youtube_playlist", tagIds: [])
    expect(APIClient.commits.count == written && APIClient.sent.last?.path == "fn_ingest_url",
           "a playlist stays on fn_ingest_url")

    APIClient.token = "not-a-jwt"
    _ = await vm.ingestUrl("example.com/c", type: "article", tagIds: [])
    expect(APIClient.commits.count == written && APIClient.sent.last?.path == "fn_ingest_url",
           "no readable uid: fn_ingest_url")
}

await run()
print("PASS")
