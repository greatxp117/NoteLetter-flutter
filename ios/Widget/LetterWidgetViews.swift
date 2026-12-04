import SwiftUI
import WidgetKit

/// The widget's views (5.100.0, ADR-293; screens/widget.md §Composition, the
/// Small/Medium/Large table and §States). Apart from the provider and the
/// bundle's `@main`, so the Runner unit bundle can compile them and draw each
/// size in each theme (WidgetFramesTests) — there is no tool that puts a
/// widget on a simulator's home screen.

struct LetterEntry: TimelineEntry {
    enum State {
        case letter(WidgetSnapshot)
        case none(WidgetSnapshot)
        case signedOut
        case refused
        /// A read failed and nothing was cached.
        case unread
        /// The gallery's placeholder: drawn redacted, no reader's letter.
        case placeholder
    }

    let date: Date
    let state: State
}

// ── The views ────────────────────────────────────────────────────────────────

@available(iOS 17.0, *)
struct LetterWidgetView: View {
    let entry: LetterEntry
    let family: WidgetFamily

    var body: some View {
        switch entry.state {
        case .letter(let s):
            letter(s.letter!, snapshot: s)
        case .placeholder:
            letter(Self.sample, snapshot: WidgetSnapshot(letter: Self.sample, readAloud: true,
                                                          nextDelivery: nil), sample: true)
                .redacted(reason: .placeholder)
        case .none:
            message(kicker: "The letter", head: "No letter yet",
                    deck: "It draws from what’s in your library so far.", search: true)
        case .unread:
            message(kicker: "The letter", head: "Your letters could not be read",
                    deck: nil, search: true)
        case .signedOut:
            message(kicker: "NoteLetter", head: "Sign in to see your letter.", deck: nil, search: false)
        case .refused:
            message(kicker: "NoteLetter", head: "Open the app on the emulator to see your letter.",
                    deck: nil, search: false)
        }
    }

    // A letter.

    @ViewBuilder
    private func letter(_ l: WidgetLetter, snapshot s: WidgetSnapshot, sample: Bool = false) -> some View {
        let day = LetterRead.day(l.generatedAt, now: entry.date)
        switch family {
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                Kicker(text: l.kicker)
                Text(l.title)
                    .font(.serif(17, weight: 600, opsz: 18))
                    .foregroundStyle(Theme.fg)
                    .lineLimit(4)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                if let foot = sample ? nil : (l.figure ?? day) {
                    Text(foot).font(.mono(10)).foregroundStyle(Theme.fgSubtle).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .widgetURL(WidgetLinks.latest)
        default:
            let large = family == .systemLarge
            VStack(alignment: .leading, spacing: 0) {
                Link(destination: WidgetLinks.latest) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Kicker(text: l.kicker)
                            Spacer(minLength: 8)
                            if let day {
                                Text(day).font(.mono(10)).foregroundStyle(Theme.fgSubtle).lineLimit(1)
                            }
                        }
                        Text(l.title)
                            .font(.serif(large ? 21 : 18, weight: 600, opsz: 20))
                            .foregroundStyle(Theme.fg)
                            .lineLimit(2)
                        if let lede = l.lede {
                            Text(lede)
                                .font(.serif(13, weight: 400, opsz: 14))
                                .foregroundStyle(Theme.fgLede)
                                .lineLimit(large ? 3 : 2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if large, let rows = l.contents, !rows.isEmpty {
                    Passages(rows: Array(rows.prefix(5)))
                        .padding(.top, 14)
                }
                Spacer(minLength: 8)
                Rectangle().fill(Theme.border).frame(height: 1)
                HStack(spacing: 8) {
                    if s.offersListen {
                        Link(destination: WidgetLinks.listen) {
                            WidgetButton(label: "Listen", glyph: "play.fill", primary: true)
                        }
                    }
                    Link(destination: WidgetLinks.search) {
                        WidgetButton(label: "Search", glyph: "magnifyingglass", primary: false)
                    }
                    Spacer(minLength: 4)
                    if !sample, let figure = l.figure {
                        Text(figure).font(.mono(10)).foregroundStyle(Theme.fgSubtle).lineLimit(1)
                    }
                }
                .padding(.top, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // No letter, signed out, a failed read.

    @ViewBuilder
    private func message(kicker: String, head: String, deck: String?, search: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Kicker(text: kicker)
            Text(head)
                .font(.serif(family == .systemSmall ? 16 : 18, weight: 600, opsz: 18))
                .foregroundStyle(Theme.fg)
                .lineLimit(3)
            // widget.md §States: the sentence belongs to the state at every
            // size; only the small size's Search is dropped.
            if let deck {
                Text(deck)
                    .font(.serif(13, weight: 400, opsz: 14))
                    .foregroundStyle(Theme.fgLede)
                    .lineLimit(family == .systemSmall ? 4 : 2)
            }
            Spacer(minLength: 0)
            if search, family != .systemSmall {
                Link(destination: WidgetLinks.search) {
                    WidgetButton(label: "Search", glyph: "magnifyingglass", primary: false)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(search ? WidgetLinks.latest : WidgetLinks.app)
    }

    static let sample = WidgetLetter(
        id: "sample", subject: "Your NoteLetter — Three things worth keeping",
        generatedAt: nil, letterNo: nil,
        lede: "A note from your librarian about what came together today.",
        contents: [
            WidgetPassage(title: "A passage", source: "A source", documentId: "d", chunkId: "c"),
            WidgetPassage(title: "Another passage", source: "Another source", documentId: "d", chunkId: "c"),
            WidgetPassage(title: "A third passage", source: "A third source", documentId: "d", chunkId: "c"),
        ],
        chunkCount: nil, hasScript: true)
}

/// Mono caps 10, letter-spaced, `--accent-text` — Letters' kicker.
@available(iOS 17.0, *)
private struct Kicker: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.mono(10, weight: .medium))
            .tracking(1.2)
            .foregroundStyle(Theme.accentText)
            .lineLimit(1)
            .widgetAccentable()
    }
}

/// §6.1 at the widget's scale: primary is `--accent` on `--accent-fg`,
/// secondary `--secondary` on `--secondary-fg`.
@available(iOS 17.0, *)
private struct WidgetButton: View {
    let label: String
    let glyph: String
    let primary: Bool
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: glyph).font(.system(size: 10, weight: .semibold))
            Text(label).font(.sans(12, weight: .medium))
        }
        .foregroundStyle(primary ? Theme.accentFg : Theme.secondaryFg)
        .padding(.horizontal, 11)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: Radius.sm + 1, style: .continuous)
                .fill(primary ? Theme.accent : Theme.secondary)
        )
    }
}

/// *In this letter*: up to five rows, `§ 01` · title · source, each opening
/// the reader at its passage.
@available(iOS 17.0, *)
private struct Passages: View {
    let rows: [WidgetPassage]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("IN THIS LETTER")
                .font(.mono(9, weight: .medium))
                .tracking(1.2)
                .foregroundStyle(Theme.fgSubtle)
                .padding(.bottom, 6)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, p in
                row(i, p)
            }
        }
    }

    @ViewBuilder
    private func row(_ i: Int, _ p: WidgetPassage) -> some View {
        let content = HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(String(format: "§ %02d", i + 1))
                .font(.mono(10))
                .foregroundStyle(Theme.accentText)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.title)
                    .font(.serif(13, weight: 500, opsz: 14))
                    .foregroundStyle(Theme.fg)
                    .lineLimit(1)
                if let src = p.sourceLine {
                    Text(src.uppercased())
                        .font(.mono(8.5))
                        .tracking(0.8)
                        .foregroundStyle(Theme.fgSubtle)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        if let url = p.link {
            Link(destination: url) { content }
        } else {
            content
        }
    }
}

