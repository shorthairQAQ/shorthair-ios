import SwiftUI

@main
struct ShorthairApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ZStack {
                if appState.isBootstrapping {
                    BootstrapSplashView(snowfallEnabled: appState.snowfallEnabled)
                } else if appState.isAuthenticated {
                    RootTabView(appState: appState)
                } else {
                    LoginView(appState: appState)
                }

                // Optional Biometric Lock Curtain
                if appState.isAuthenticated && appState.isBiometricLocked {
                    BiometricLockView {
                        withAnimation(.easeOut(duration: 0.25)) {
                            appState.isBiometricLocked = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(90)
                }

                // Global Floating Toast Banner
                VStack {
                    if let toast = appState.currentToast {
                        ToastBannerView(toast: toast)
                            .padding(.top, 10)
                            .padding(.horizontal, 18)
                    }
                    Spacer()
                }
                .allowsHitTesting(false)
                .zIndex(100)
            }
            .preferredColorScheme(appState.appearance.preferredColorScheme)
            .animation(.easeInOut(duration: 0.24), value: appState.isAuthenticated)
            .animation(.easeInOut(duration: 0.22), value: appState.isBootstrapping)
            .task {
                await appState.bootstrap()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background && appState.isAuthenticated && appState.biometricLockEnabled {
                    appState.isBiometricLocked = true
                }
            }
        }
    }
}

private struct BootstrapSplashView: View {
    @Environment(\.colorScheme) private var colorScheme
    let snowfallEnabled: Bool

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        VStack(spacing: 16) {
            Image("AvatarDefault")
                .resizable()
                .scaledToFill()
                .frame(width: 78, height: 78)
                .clipShape(Circle())
                .overlay(Circle().stroke(p.sakura.opacity(0.6), lineWidth: 2))
                .shadow(color: p.shadowColor, radius: 12, x: 0, y: 5)
            Text("shorthair's studio")
                .font(BlogFont.serif(20, weight: .semibold))
                .foregroundStyle(p.ink)
            ProgressView()
                .tint(p.rose)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            BlogBackgroundView(snowfallEnabled: snowfallEnabled)
        }
    }
}
