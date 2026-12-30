import LocalAuthentication
import SwiftUI

struct BiometricLockView: View {
    @Environment(\.colorScheme) private var colorScheme
    let onUnlock: () -> Void
    @State private var authError: String?
    @State private var isAuthenticating = false

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 22) {
                Image("AvatarDefault")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 82, height: 82)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(p.sakura.opacity(0.7), lineWidth: 2))
                    .shadow(color: p.shadowColor, radius: 14, x: 0, y: 6)

                VStack(spacing: 6) {
                    Text("shorthair 已锁定")
                        .font(BlogFont.serif(21, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text("验证身份以继续管理你的博客")
                        .font(.system(size: 13.5))
                        .foregroundStyle(p.inkMuted)
                }

                if let authError {
                    Text(authError)
                        .font(.system(size: 12.5))
                        .foregroundStyle(p.danger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

                Button {
                    authenticate()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "faceid")
                            .font(.system(size: 18, weight: .medium))
                        Text(isAuthenticating ? "验证中…" : "点击解锁")
                            .font(.system(size: 15.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 13)
                    .background(Capsule().fill(p.roseButtonGradient))
                    .shadow(color: p.rose.opacity(0.32), radius: 12, x: 0, y: 5)
                }
                .disabled(isAuthenticating)
                .buttonStyle(.plain)
            }
        }
        .background {
            BlogBackgroundView(snowfallEnabled: true)
        }
        .onAppear {
            authenticate()
        }
    }

    private func authenticate() {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        authError = nil

        let context = LAContext()
        var error: NSError?
        let reason = "解锁 shorthair 博客管理后台"

        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, evalError in
                DispatchQueue.main.async {
                    isAuthenticating = false
                    if success {
                        Haptics.success()
                        onUnlock()
                    } else if let evalError {
                        authError = evalError.localizedDescription
                    }
                }
            }
        } else {
            isAuthenticating = false
            onUnlock()
        }
    }
}
