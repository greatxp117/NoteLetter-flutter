import SwiftUI

// MARK: - §6.1 · State — Held

/// A control that cannot be pressed right now — **disabled** for any reason,
/// **waiting** out a cooldown, or **busy** with its own request — is drawn
/// held: the whole control at `--held-opacity` (`Held.opacity`), its fill,
/// label and countdown together (4.108.0, ADR-145; every such control since
/// 2026-10-13). Web's `:disabled` rules; Flutter's `AppSpacing.heldOpacity`.
///
/// It reads the ENVIRONMENT, so a control disabled by an ancestor
/// (`PrimaryButton(…).disabled(!canSubmit)`) is held too. Here and not in its
/// own file because the share extension compiles the kit's buttons, which
/// use it, and compiles this file.
///
/// Never on a `.plain` button: `.plain` halves a disabled label on its own,
/// so the two together draw a held control at a quarter (`HeldTests`).
struct KitHeldOpacity: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.opacity(isEnabled ? 1 : Held.opacity)
    }
}

extension View {
    /// Disable this control when `held`, and draw it held whenever it is
    /// disabled — by `held` or by an ancestor's `.disabled`.
    func kitHeld(_ held: Bool = false) -> some View {
        modifier(KitHeldOpacity()).disabled(held)
    }
}
