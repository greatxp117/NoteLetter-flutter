import XCTest
// 5.100.0 (ADR-293, F-215): the home-screen widget's reader. `LetterRead.swift`
// is compiled into this bundle from ios/Widget (tool/add_widget_target.rb), so
// what these tests hold to screens/widget.md is the widget's own code.

/// The featured rule, the Firestore REST decoding, the figures and the links
/// the widget draws (screens/widget.md §Data, §Composition, §Deep links).
final class WidgetLetterReadTests: XCTestCase {
    private func s(_ v: String) -> [String: Any] { ["stringValue": v] }
    private func i(_ v: Int) -> [String: Any] { ["integerValue": String(v)] }

    private func doc(_ id: String, _ fields: [String: Any]) -> [String: Any] {
        ["document": ["name": "projects/p/databases/(default)/documents/newsletters/\(id)",
                      "fields": fields]]
    }

    private let built: [String: Any] = [
        "subject": ["stringValue": "Your NoteLetter — On braising"],
        "status": ["stringValue": "sent"],
        "kind": ["stringValue": "daily"],
        "generated_at": ["timestampValue": "2026-12-04T07:00:12.123456Z"],
        "letter_no": ["integerValue": "4"],
        "lede": ["stringValue": "Three passages found each other today."],
        "narration_text": ["stringValue": "NoteLetter, number 4."],
        "chunk_ids": ["arrayValue": ["values": [["stringValue": "a"], ["stringValue": "b"]]]],
        "contents": ["arrayValue": ["values": [
            ["mapValue": ["fields": [
                "title": ["stringValue": "The crowded pan"],
                "source": ["stringValue": "Salt Fat Acid Heat"],
                "document_id": ["stringValue": "d1"],
                "chunk_id": ["stringValue": "c1"],
            ]]],
            ["mapValue": ["fields": [
                "title": ["stringValue": "Field notes"],
                "source": ["stringValue": "Field Notes"],
                "document_id": ["stringValue": "d2"],
                "chunk_id": ["stringValue": "c2"],
            ]]],
        ]]],
    ]

    func testTheFeaturedLetterSkipsWhatIsNotABuiltDailyLetter() throws {
        let answer: [[String: Any]] = [
            doc("pending", ["status": s("generating"), "subject": ["nullValue": NSNull()]]),
            doc("failed", ["status": s("error"), "subject": s("Your NoteLetter — failed")]),
            doc("empty", ["status": s("empty"), "subject": s("Your NoteLetter — empty")]),
            doc("readings", ["kind": s("scripture"), "status": s("sent"), "subject": s("Readings")]),
            doc("n1", built),
        ]
        let rows = try XCTUnwrap(LetterRead.rows(from: answer))
        let l = try XCTUnwrap(LetterRead.featured(rows))
        XCTAssertEqual(l.id, "n1")
        XCTAssertEqual(l.title, "On braising")
        XCTAssertEqual(l.kicker, "The letter · No. 4")
        XCTAssertEqual(l.lede, "Three passages found each other today.")
        XCTAssertTrue(l.hasScript)
        XCTAssertNotNil(l.generatedAt, "a fractional-second timestamp is read")
        // `contents` counts before `chunk_ids` (ADR-109's figure), and with
        // no `reading_minutes` a minute a passage (ADR-299).
        XCTAssertEqual(l.figure, "2 passages · ~2 min")
    }

    func testAKindlessRecordIsADailyLetter() throws {
        var older = built
        older.removeValue(forKey: "kind")
        older.removeValue(forKey: "contents")
        older.removeValue(forKey: "narration_text")
        older.removeValue(forKey: "letter_no")
        older.removeValue(forKey: "lede")
        let l = try XCTUnwrap(LetterRead.featured(try XCTUnwrap(LetterRead.rows(from: [doc("old", older)]))))
        XCTAssertEqual(l.kicker, "The letter", "no number, no `No.`")
        XCTAssertNil(l.lede, "an older letter has no lede, and the body is never parsed for one")
        XCTAssertFalse(l.hasScript)
        XCTAssertEqual(l.figure, "2 passages · ~2 min", "falls back to chunk_ids, a minute a passage")
    }

    func testTheFigureSaysTheLettersOwnReadingTime() throws {
        var measured = built
        measured["reading_minutes"] = ["integerValue": "7"]
        let l = try XCTUnwrap(LetterRead.featured(try XCTUnwrap(LetterRead.rows(from: [doc("m", measured)]))))
        XCTAssertEqual(l.figure, "2 passages · ~7 min", "reading_minutes, 5.109.0 (ADR-302)")
        XCTAssertTrue(LetterRead.projection.contains("reading_minutes"))
        var zero = built
        zero["reading_minutes"] = ["integerValue": "0"]
        let z = try XCTUnwrap(LetterRead.featured(try XCTUnwrap(LetterRead.rows(from: [doc("z", zero)]))))
        XCTAssertEqual(z.figure, "2 passages · ~2 min", "0 is not a reading time")
    }

    func testAFailedReadIsNeverAnEmptyOne() {
        XCTAssertNil(LetterRead.rows(from: ["error": ["code": 403]]))
        XCTAssertNil(LetterRead.rows(from: [["error": ["code": 9, "message": "index"]]]))
        // An answer with no documents IS an empty one: the reader has none yet.
        let rows = LetterRead.rows(from: [["readTime": "2026-12-04T07:00:00Z"]])
        XCTAssertEqual(rows?.count, 0)
        XCTAssertNil(LetterRead.featured(rows ?? []))
    }

    func testListenIsTheSwitchAndTheScript() throws {
        let l = try XCTUnwrap(LetterRead.featured(try XCTUnwrap(LetterRead.rows(from: [doc("n1", built)]))))
        XCTAssertTrue(WidgetSnapshot(letter: l, readAloud: true, nextDelivery: nil).offersListen)
        XCTAssertFalse(WidgetSnapshot(letter: l, readAloud: false, nextDelivery: nil).offersListen)
        var unscripted = built
        unscripted["narration_text"] = s("   ")
        let u = try XCTUnwrap(LetterRead.featured(try XCTUnwrap(LetterRead.rows(from: [doc("n2", unscripted)]))))
        XCTAssertFalse(WidgetSnapshot(letter: u, readAloud: true, nextDelivery: nil).offersListen)
    }

    func testThePassagesLinkToTheReaderAndDropARepeatedSource() throws {
        let l = try XCTUnwrap(LetterRead.featured(try XCTUnwrap(LetterRead.rows(from: [doc("n1", built)]))))
        let rows = try XCTUnwrap(l.contents)
        XCTAssertEqual(rows[0].link?.absoluteString, "noteletter://app/reader/d1?p=c1")
        XCTAssertEqual(rows[0].sourceLine, "Salt Fat Acid Heat")
        XCTAssertNil(rows[1].sourceLine, "a source that repeats the title is dropped")
        XCTAssertEqual(WidgetLinks.listen.absoluteString, "noteletter://app/letters/latest?listen=1")
        XCTAssertEqual(WidgetLinks.search.absoluteString, "noteletter://app/search")
    }

    func testTheQueryProjectsAndNeverReadsTheBody() throws {
        let q = LetterRead.query(uid: "u1")["structuredQuery"] as? [String: Any]
        let select = (q?["select"] as? [String: Any])?["fields"] as? [[String: String]]
        let names = Set(select?.compactMap { $0["fieldPath"] } ?? [])
        XCTAssertFalse(names.contains("html_body"))
        XCTAssertTrue(names.isSuperset(of: ["subject", "narration_text", "contents", "letter_no", "lede"]))
        XCTAssertEqual(q?["limit"] as? Int, 10)
    }

    func testReloadsHourlyOrJustAfterTheNextDelivery() throws {
        let now = try XCTUnwrap(LetterRead.timestamp("2026-12-04T06:30:00Z"))
        let settings: [String: Any] = ["fields": [
            "enabled": ["booleanValue": true],
            "deliveryTime": s("06:45"),
            "timezone": s("UTC"),
            "readAloud": ["booleanValue": true],
        ]]
        let read = LetterRead.settings(settings, now: now)
        XCTAssertTrue(read.readAloud)
        XCTAssertEqual(read.next, LetterRead.timestamp("2026-12-04T06:45:00Z"))
        XCTAssertEqual(LetterRead.reloadDate(now: now, nextDelivery: read.next),
                       LetterRead.timestamp("2026-12-04T06:50:00Z"))
        XCTAssertEqual(LetterRead.reloadDate(now: now, nextDelivery: nil), now.addingTimeInterval(3600))
        // Paused: no delivery to wait for, and absent `readAloud` is off.
        let paused = LetterRead.settings(["fields": ["enabled": ["booleanValue": false]]], now: now)
        XCTAssertNil(paused.next)
        XCTAssertFalse(paused.readAloud)
        XCTAssertFalse(LetterRead.settings(nil, now: now).readAloud, "no document is the defaults")
    }

    func testTheDayIsThisMorningOrTheShortDate() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let now = try XCTUnwrap(LetterRead.timestamp("2026-12-04T09:00:00Z"))
        XCTAssertEqual(LetterRead.day(LetterRead.timestamp("2026-12-04T07:00:00Z"), now: now, calendar: cal),
                       "This morning")
        XCTAssertEqual(LetterRead.day(LetterRead.timestamp("2026-12-03T07:00:00Z"), now: now, calendar: cal),
                       "Dec 3")
    }
}
