import SwiftUI

/// The main button: plain ink, whatever the page's color (web's `.btn-primary`).
struct PrimaryButton: View {
    let title: String
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.s2) {
                if isLoading {
                    ProgressView().tint(Theme.solidFg)
                }
                Text(title).font(.sans(15, weight: 600))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.s3)
            .foregroundStyle(Theme.solidFg)
            .background(Theme.solid)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md))
        }
        // §6.1 State — Held: busy, or disabled by the caller.
        .kitHeld(isLoading)
    }
}
