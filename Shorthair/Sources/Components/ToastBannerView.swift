import SwiftUI

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool

    init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }
}

struct ToastBannerView: View {
    @Environment(\.colorScheme) private var colorScheme
    let toast: ToastMessage

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        HStack(spacing: 8) {
            Image(systemName: toast.isError ? "exclamationmark.circle.fill" : "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(toast.isError ? p.danger : p.rose)
            Text(toast.text)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(p.ink)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule()
                        .stroke(toast.isError ? p.danger.opacity(0.35) : p.sakura.opacity(0.45), lineWidth: 1)
                )
        )
        .shadow(color: p.shadowColor, radius: 14, x: 0, y: 6)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
