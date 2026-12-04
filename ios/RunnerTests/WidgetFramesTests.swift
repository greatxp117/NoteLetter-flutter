import SwiftUI
import WidgetKit
import XCTest
// 5.100.0 (ADR-293, F-215): the home-screen widget drawn at each size, in
// each theme and state, from its own views (`LetterWidgetViews.swift`,
// compiled in from ios/Widget by tool/add_widget_target.rb). Nothing puts a
// widget on a simulator's home screen, so this is how the widget is SEEN.

/// Draws every frame and checks each drew something. With
/// `TEST_RUNNER_WIDGET_FRAMES_DIR` set (xcodebuild passes it on as
/// `WIDGET_FRAMES_DIR`), the PNGs are written there to be looked at.
@MainActor
final class WidgetFramesTests: XCTestCase {
    /// An iPhone 17 Pro's widget sizes, in points.
    private let sizes: [(WidgetFamily, String, CGSize)] = [
        (.systemSmall, "small", CGSize(width: 170, height: 170)),
        (.systemMedium, "medium", CGSize(width: 364, height: 170)),
        (.systemLarge, "large", CGSize(width: 364, height: 382)),
    ]

    private static var fontsRegistered = false

    /// The app's own faces, from the Flutter assets the test host carries.
    private func registerFonts() {
        guard !Self.fontsRegistered else { return }
        Self.fontsRegistered = true
        let root = Bundle.main.bundleURL
        let names = ["SourceSerif4-Variable", "SourceSerif4-Italic-Variable", "Geist-Regular",
                     "Geist-Medium", "Geist-SemiBold", "GeistMono-Regular", "GeistMono-Medium"]
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        while let url = walker?.nextObject() as? URL {
            guard url.pathExtension == "ttf", names.contains(url.deletingPathExtension().lastPathComponent)
            else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    private func letter(script: Bool, contents: Int) -> WidgetLetter {
        let rows = [
            WidgetPassage(title: "The crowded pan", source: "Salt Fat Acid Heat", documentId: "d1", chunkId: "c1"),
            WidgetPassage(title: "Love the questions", source: "Letters to a Young Poet", documentId: "d2", chunkId: "c2"),
            WidgetPassage(title: "Field Notes", source: "Field Notes", documentId: "d3", chunkId: "c3"),
            WidgetPassage(title: "On attention as a kind of prayer", source: "Gravity and Grace", documentId: "d4", chunkId: "c4"),
            WidgetPassage(title: "The long way round", source: "A Pattern Language", documentId: "d5", chunkId: "c5"),
        ]
        return WidgetLetter(
            id: "n1", subject: "Your NoteLetter — Heat, patience and the questions we keep",
            generatedAt: Date(), letterNo: 42,
            lede: "Three passages found each other today: one about a crowded pan, one about living the questions, and one about paying attention.",
            contents: Array(rows.prefix(contents)), chunkCount: contents, hasScript: script)
    }

    private func states() -> [(String, LetterEntry.State)] {
        let l = letter(script: true, contents: 5)
        return [
            ("letter-listen", .letter(WidgetSnapshot(letter: l, readAloud: true, nextDelivery: nil))),
            ("letter", .letter(WidgetSnapshot(letter: letter(script: false, contents: 3), readAloud: true,
                                              nextDelivery: nil))),
            ("none", .none(WidgetSnapshot(letter: nil, readAloud: false, nextDelivery: nil))),
            ("unread", .unread),
            ("signed-out", .signedOut),
            ("placeholder", .placeholder),
        ]
    }

    func testEveryFrameDraws() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("the widget is iOS 17+") }
        registerFonts()
        let out = ProcessInfo.processInfo.environment["WIDGET_FRAMES_DIR"].map { URL(fileURLWithPath: $0) }
        if let out { try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true) }
        var drawn = 0
        for (family, name, size) in sizes {
            for (state, s) in states() {
                for scheme in [ColorScheme.light, .dark] {
                    let view = LetterWidgetView(entry: LetterEntry(date: Date(), state: s), family: family)
                        .padding(16)
                        .frame(width: size.width, height: size.height)
                        .background(Theme.bg)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .environment(\.colorScheme, scheme)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 3
                    let image = try XCTUnwrap(renderer.uiImage, "\(name) \(state) drew nothing")
                    XCTAssertEqual(image.size.width, size.width, accuracy: 1)
                    let png = try XCTUnwrap(image.pngData())
                    XCTAssertGreaterThan(png.count, 2_000, "\(name) \(state) is blank")
                    if let out {
                        let theme = scheme == .dark ? "dark" : "light"
                        try png.write(to: out.appendingPathComponent("widget-\(name)-\(state).\(theme).png"))
                    }
                    drawn += 1
                }
            }
        }
        XCTAssertEqual(drawn, 3 * 6 * 2)
    }
}
