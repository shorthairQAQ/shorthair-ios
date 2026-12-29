import Foundation
import Observation
import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case moments
    case mood
    case terminal
    case studio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .moments:  return "说说"
        case .mood:     return "心情"
        case .terminal: return "终端"
        case .studio:   return "站点"
        }
    }

    var icon: String {
        switch self {
        case .moments:  return "text.bubble"
        case .mood:     return "face.smiling"
        case .terminal: return "terminal"
        case .studio:   return "slider.horizontal.3"
        }
    }

    var activeIcon: String {
        switch self {
        case .moments:  return "text.bubble.fill"
        case .mood:     return "face.smiling.inverse"
        case .terminal: return "terminal.fill"
        case .studio:   return "slider.horizontal.3"
        }
    }
}

@MainActor
@Observable
final class AppState {
    let api = BlogAPIClient()
    let audioPlayer = AudioPreviewPlayer()

    var isBootstrapping = true
    var isAuthenticated = false
    var isBiometricLocked = false

    var selectedTab: MainTab = .moments
    var showMomentComposer = false
    var siteSettings: SiteSettings = .default
    var terminalAlertCount = 0

    var momentsRefreshToken = UUID()
    var lastPublishedMoment: Moment?
    var hasSavedDraft: Bool = DraftStore.load() != nil

    var currentToast: ToastMessage?
    private var toastTask: Task<Void, Never>?

    var appearance: AppAppearance {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: "shorthair.ui.appearance")
        }
    }

    var snowfallEnabled: Bool {
        didSet {
            UserDefaults.standard.set(snowfallEnabled, forKey: "shorthair.ui.snowfall")
        }
    }

    var biometricLockEnabled: Bool {
        didSet {
            UserDefaults.standard.set(biometricLockEnabled, forKey: "shorthair.security.biometric")
        }
    }

    init() {
        let rawApp = UserDefaults.standard.string(forKey: "shorthair.ui.appearance") ?? AppAppearance.system.rawValue
        self.appearance = AppAppearance(rawValue: rawApp) ?? .system

        if UserDefaults.standard.object(forKey: "shorthair.ui.snowfall") == nil {
            self.snowfallEnabled = true
        } else {
            self.snowfallEnabled = UserDefaults.standard.bool(forKey: "shorthair.ui.snowfall")
        }

        self.biometricLockEnabled = UserDefaults.standard.bool(forKey: "shorthair.security.biometric")
    }

    func bootstrap() async {
        isBootstrapping = true
        let authed = await api.pingAdmin()
        isAuthenticated = authed
        if authed {
            if biometricLockEnabled {
                isBiometricLocked = true
            }
            await refreshSiteMetadata()
        }
        isBootstrapping = false
    }

    func login(password: String, rememberPassword: Bool) async throws {
        try await api.login(password: password, rememberPassword: rememberPassword)
        isAuthenticated = true
        isBiometricLocked = false
        await refreshSiteMetadata()
        showToast("欢迎回来，shorthair ✨")
    }

    func logout() async {
        audioPlayer.stop(clearSong: true)
        await api.logout()
        isAuthenticated = false
        isBiometricLocked = false
        terminalAlertCount = 0
        showToast("已退出管理员登录")
    }

    func refreshSiteMetadata() async {
        if let settings = try? await api.fetchSiteSettings() {
            siteSettings = settings
        }
        if let logs = try? await api.fetchLogs(category: .all, limit: 10), let c = logs.counts {
            terminalAlertCount = c.error + c.security
        }
    }

    func showToast(_ text: String, isError: Bool = false) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            currentToast = ToastMessage(text, isError: isError)
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                currentToast = nil
            }
        }
    }
}
