import SwiftUI
#if canImport(UIKit)
import UIKit
/// The platform's dynamic color type: the two constructors are all that differs between them.
typealias PlatformColor = UIColor
#else
import AppKit
typealias PlatformColor = NSColor
#endif

extension PlatformColor {
    convenience init(hex: String, alpha: CGFloat = 1) {
        var sanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        sanitized = sanitized.replacingOccurrences(of: "#", with: "")
        var rgb: UInt64 = 0
        Scanner(string: sanitized).scanHexInt64(&rgb)
        let r = CGFloat((rgb & 0xFF0000) >> 16) / 255
        let g = CGFloat((rgb & 0x00FF00) >> 8) / 255
        let b = CGFloat(rgb & 0x0000FF) / 255
        #if canImport(UIKit)
        self.init(red: r, green: g, blue: b, alpha: alpha)
        #else
        // sRGB explicitly: NSColor's `init(red:…)` is deviceRGB, which is not
        // the space these hexes were measured in.
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
        #endif
    }
}

extension Color {
    /// One token, two appearances. The pair is resolved by the SYSTEM at draw
    /// time, which is what makes a token flip at all.
    static func token(light: PlatformColor, dark: PlatformColor) -> Color {
        #if canImport(UIKit)
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
        #else
        return Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        })
        #endif
    }
}

/// The tokens the app's two extensions draw with, light and dark: design-tokens.md's, in the look of
/// 5.126.0 (ADR-319). One color behind everything, near white by day and dark plum at night, and plain
/// ink on it. The share sheet adds to the library, so its one bright color is the library's; the widget
/// is the latest letter, so it is drawn on the letter's own sheet (`LetterSheet`). Only what a view here
/// draws is declared. `test/contract/native_colors_test.dart` compares each with the app's own.
enum Theme {
    // Surfaces
    static let bg = Color.token(light: PlatformColor(hex: "FCFBFA"), dark: PlatformColor(hex: "1F151E"))
    static let surface = Color.token(light: PlatformColor(hex: "FFFFFF"), dark: PlatformColor(hex: "281E27"))
    static let surfaceRaised = Color.token(light: PlatformColor(hex: "F5F3F2"), dark: PlatformColor(hex: "352935"))

    // Text
    static let fg = Color.token(light: PlatformColor(hex: "1F151E"), dark: PlatformColor(hex: "FFF9F4"))
    static let fgMuted = Color.token(light: PlatformColor(hex: "453C44"), dark: PlatformColor(hex: "C6BEBD"))
    static let fgSubtle = Color.token(light: PlatformColor(hex: "60575E"), dark: PlatformColor(hex: "ABA3A4"))
    static let fgLede = Color.token(light: PlatformColor(hex: "453C44"), dark: PlatformColor(hex: "D2CBC9"))

    // Lines, and what is under the hand
    static let border = Color.token(light: PlatformColor(hex: "1F151E", alpha: 0.11), dark: PlatformColor(hex: "FFF9F4", alpha: 0.11))
    static let borderStrong = Color.token(light: PlatformColor(hex: "1F151E", alpha: 0.22), dark: PlatformColor(hex: "FFF9F4", alpha: 0.22))
    static let rule = Color.token(light: PlatformColor(hex: "1F151E", alpha: 0.08), dark: PlatformColor(hex: "FFF9F4", alpha: 0.08))
    static let hoverStrong = Color.token(light: PlatformColor(hex: "1F151E", alpha: 0.09), dark: PlatformColor(hex: "FFF9F4", alpha: 0.09))

    // The filled button and every solid control are ink on every page, whatever its part.
    static let solid = Color.token(light: PlatformColor(hex: "1F151E"), dark: PlatformColor(hex: "FFF9F4"))
    static let solidFg = Color.token(light: PlatformColor(hex: "FCFBFA"), dark: PlatformColor(hex: "1F151E"))

    // The accent is the library's (component-kit §1.6): a ticked box, and nothing that is only a word.
    static let accent = Color.token(light: PlatformColor(hex: "0B6646"), dark: PlatformColor(hex: "63D89F"))

    // Status
    static let positiveText = Color.token(light: PlatformColor(hex: "495936"), dark: PlatformColor(hex: "A8BC8F"))
    /// The severity in words, never the fill of a destructive control (4.35.0, ADR-072).
    static let criticalText = Color.token(light: PlatformColor(hex: "9D352D"), dark: PlatformColor(hex: "F08C7E"))
}

/// The letter's own sheet of solid color, and what is written on it (design-tokens.md §Grounds): the
/// words, the hairline and the quiet button are the sheet's.
enum LetterSheet {
    static let ground = Color.token(light: PlatformColor(hex: "FFBFCA"), dark: PlatformColor(hex: "6A1A36"))
    static let fg = Color.token(light: PlatformColor(hex: "3A1319"), dark: PlatformColor(hex: "FFE9EF"))
    static let fgMuted = Color.token(light: PlatformColor(hex: "53282E"), dark: PlatformColor(hex: "EBCBD3"))
    static let border = Color.token(light: PlatformColor(hex: "3A1319", alpha: 0.24), dark: PlatformColor(hex: "FFE9EF", alpha: 0.24))
    static let secondary = Color.token(light: PlatformColor(hex: "3A1319", alpha: 0.14), dark: PlatformColor(hex: "FFE9EF", alpha: 0.14))
}

/// The twenty shelf colors (`screens/library.md` §Shelf color): the same names
/// and values as Flutter's `AppColors.shelfColors` / `shelfColorsDark` and web's
/// `--shelf-{name}`. The stored value is the name, and what a name paints flips
/// with the theme (4.117.0, ADR-154). Here because this file is where a color
/// literal may live.
extension Theme {
    /// In the spec's order: the first is the form's default.
    static let shelfSwatches: [(id: String, label: String)] = [
        ("sage-500", "Moss"),
        ("sage-700", "Deep moss"),
        ("olive-500", "Olive"),
        ("teal-500", "Teal"),
        ("teal-700", "Deep teal"),
        ("indigo-500", "Cornflower"),
        ("indigo-700", "Navy"),
        ("plum-500", "Plum"),
        ("plum-600", "Deep plum"),
        ("rose-500", "Rose"),
        ("rose-700", "Madder"),
        ("brick-400", "Vermilion"),
        ("brick-500", "Brick"),
        ("brick-700", "Oxblood"),
        ("ochre-500", "Ochre"),
        ("ochre-700", "Umber"),
        ("sand-500", "Sand"),
        ("ink-300", "Slate"),
        ("ink-400", "Deep slate"),
        ("ink-500", "Graphite"),
    ]

    private static let shelfPairs: [String: (light: String, dark: String)] = [
        "sage-500": ("6F8159", "A8BC8F"),
        "sage-700": ("495936", "779158"),
        "olive-500": ("74773A", "AEB16F"),
        "teal-500": ("2E7774", "6DB0AB"),
        "teal-700": ("1E5452", "4F9894"),
        "indigo-500": ("4C5C9C", "8D9BD8"),
        "indigo-700": ("2D3A6A", "7C8ACB"),
        "plum-500": ("3F2C3E", "C9A6C6"),
        "plum-600": ("2D1F2E", "A279A4"),
        "rose-500": ("A65A6C", "D48F9F"),
        "rose-700": ("7E3448", "C77A8E"),
        "brick-400": ("D9482F", "EE7B62"),
        "brick-500": ("9D352D", "CF7871"),
        "brick-700": ("6E1F18", "CB584E"),
        "ochre-500": ("A47A2C", "D3A85E"),
        "ochre-700": ("7A5634", "B78F6A"),
        "sand-500": ("9A8466", "C7B293"),
        "ink-300": ("848B9E", "B5BAC6"),
        "ink-400": ("4E5566", "939BAD"),
        "ink-500": ("2C3142", "737C98"),
    ]

    /// A `/tags.color` value. nil for anything unrecognized, so the caller falls
    /// back to its own muted color: never an error. A legacy 6-digit hex is
    /// permanently valid, and paints the same in both themes.
    static func shelfColor(_ value: String?) -> Color? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        if let pair = shelfPairs[value] {
            return Color.token(light: PlatformColor(hex: pair.light), dark: PlatformColor(hex: pair.dark))
        }
        let hex = value.replacingOccurrences(of: "#", with: "")
        guard hex.count == 6, hex.allSatisfy(\.isHexDigit) else { return nil }
        return Color(PlatformColor(hex: hex))
    }
}

/// `--shadow-2` (`theme.css`), cast in the ink at low alpha in both themes. A CSS shadow is two layers,
/// so this is two `.shadow` calls.
extension View {
    /// CSS's `-4px` spread has no SwiftUI spelling; a blur of 14 at radius 5 (SwiftUI's radius is
    /// roughly half the CSS blur) with the offset kept is the nearest drawable.
    func shadow2() -> some View {
        shadow(color: Color(PlatformColor(hex: "1F151E", alpha: 0.04)), radius: 0, y: 1)
            .shadow(color: Color(PlatformColor(hex: "1F151E", alpha: 0.10)), radius: 5, y: 4)
    }
}

extension View {
    /// A one-line text field on the app's own ground: `--surface` with a
    /// `--border` edge. `.roundedBorder` paints the system's field instead —
    /// black in dark (Settings' "Add topic", ruled 2026-10-14; the Add Source
    /// and share sheets' fields drew the same). About 36pt tall, so the
    /// curvature rule's 0.25 × height is 9, which rounds to `Radius.md` (10).
    func kitField() -> some View {
        textFieldStyle(.plain)
            .foregroundStyle(Theme.fg)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Radius.md, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }
}
