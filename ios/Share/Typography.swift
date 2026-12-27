import SwiftUI
import UIKit

/// The faces, as theme.css's --font-serif and --font-sans. Both are the app's own variable files.
enum AppFont {
    static let serif = "SourceSerif4Roman-Regular"
    static let serifItalic = "SourceSerif4Italic-Italic"
    static let sans = "Geist-Regular"
}

/// Their axes: `wght` in all three files, and `opsz` 8–60 in the two serif ones.
enum FontAxis {
    static let wght = 0x7767_6874
    static let opsz = 0x6F70_737A

    static func face(_ name: String, _ size: CGFloat, _ axes: [Int: CGFloat]) -> UIFont {
        let variation = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
        return UIFont(descriptor: UIFontDescriptor(fontAttributes: [.name: name, variation: axes]), size: size)
    }
}

extension Font {
    /// The sans at a stated weight (`--label` is 550 and the app's own sentences are 450, and
    /// `Font.Weight` has a name for neither), sized with the reader's text setting as a custom font is.
    static func sans(_ size: CGFloat, weight: CGFloat = 400) -> Font {
        let scaled = UIFontMetrics(forTextStyle: .body).scaledValue(for: size)
        return Font(FontAxis.face(AppFont.sans, scaled, [FontAxis.wght: weight]) as CTFont)
    }

    /// The same, with every digit as wide as the next: a count, a day, a figure.
    static func figure(_ size: CGFloat, weight: CGFloat = 400) -> Font {
        sans(size, weight: weight).monospacedDigit()
    }

    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom(AppFont.serif, size: size).weight(weight)
    }

    /// The serif at a stated optical size and weight, as the reference sets them. Left to itself
    /// CoreText chooses the optical size, which is not the number web names.
    static func serif(_ size: CGFloat, weight: CGFloat, opsz: CGFloat, italic: Bool = false) -> Font {
        Font(FontAxis.face(italic ? AppFont.serifItalic : AppFont.serif, size,
                           [FontAxis.wght: weight, FontAxis.opsz: opsz]) as CTFont)
    }
}

/// theme.css's roles, the ones the share sheet writes in.
extension View {
    func h3Style() -> some View {
        font(.serif(21, weight: .semibold))
            .tracking(-0.2)
            .foregroundStyle(Theme.fg)
    }

    /// `--label`: what a thing is called, over it. Sentence case, never spaced capitals.
    func labelStyle() -> some View {
        font(.sans(13.5, weight: 550))
            .foregroundStyle(Theme.fgMuted)
    }

    func metaStyle() -> some View {
        font(.sans(13))
            .foregroundStyle(Theme.fgSubtle)
    }
}
