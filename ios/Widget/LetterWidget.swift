import AppIntents
import SwiftUI
import WidgetKit

/// The home-screen widget (5.100.0, ADR-293; screens/widget.md): the latest
/// letter at a glance, Search, and the letter read aloud when the reader has
/// turned that on.

struct LetterProvider: TimelineProvider {
    func placeholder(in context: Context) -> LetterEntry {
        LetterEntry(date: Date(), state: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (LetterEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        Task { completion(await entry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LetterEntry>) -> Void) {
        Task {
            let now = Date()
            let e = await entry(now: now)
            var next: Date? = nil
            if case .letter(let s) = e.state { next = s.nextDelivery }
            if case .none(let s) = e.state { next = s.nextDelivery }
            completion(Timeline(entries: [e],
                                policy: .after(LetterRead.reloadDate(now: now, nextDelivery: next))))
        }
    }

    private func entry(now: Date = Date()) async -> LetterEntry {
        switch await WidgetStore.load(now: now) {
        case .signedOut: return LetterEntry(date: now, state: .signedOut)
        case .refused: return LetterEntry(date: now, state: .refused)
        case .read(let s), .failed(.some(let s)):
            return LetterEntry(date: now, state: s.letter == nil ? .none(s) : .letter(s))
        case .failed(.none): return LetterEntry(date: now, state: .unread)
        }
    }
}

struct LetterWidget: Widget {
    let kind = "NoteLetterLetter"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: LetterProvider()) { entry in
            FamilyView(entry: entry)
                .containerBackground(LetterSheet.ground, for: .widget)
        }
        .configurationDisplayName("The letter")
        .description("Your latest letter, Search, and the letter read aloud.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

/// Reads the family from WidgetKit and hands it to the view, which takes it as
/// a value so the unit bundle can draw each size (WidgetFramesTests).
@available(iOS 17.0, *)
private struct FamilyView: View {
    let entry: LetterEntry
    @Environment(\.widgetFamily) private var family
    var body: some View { LetterWidgetView(entry: entry, family: family) }
}

// ── The Search control (iOS 18+) ─────────────────────────────────────────────

@available(iOS 18.0, *)
struct OpenSearchIntent: AppIntent {
    static let title: LocalizedStringResource = "Search NoteLetter"
    static let description = IntentDescription("Opens NoteLetter's Search, ready to type.")
    static let isDiscoverable = true

    func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(WidgetLinks.search))
    }
}

@available(iOS 18.0, *)
struct SearchControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NoteLetterSearch") {
            ControlWidgetButton(action: OpenSearchIntent()) {
                Label("Search NoteLetter", systemImage: "magnifyingglass")
            }
        }
        .displayName("Search NoteLetter")
        .description("Opens Search, ready to type.")
    }
}

@main
struct NoteLetterWidgets: WidgetBundle {
    @WidgetBundleBuilder
    var body: some Widget {
        LetterWidget()
        if #available(iOS 18.0, *) {
            SearchControl()
        }
    }
}
