import SwiftUI

/// Component kit §14.2 — Inline rejection (contract 4.33.0, ADR-070).
///
/// One line at the control that refused, carrying the server's message verbatim
/// and **no reference id**: the reader is the one who fixes a rejected value,
/// so an id they cannot use is noise.
struct KitFailureInline: View {
    let message: String

    init(_ message: String) {
        self.message = message
    }

    var body: some View {
        Text(message)
            .font(.sans(13))
            .foregroundStyle(Theme.criticalText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
