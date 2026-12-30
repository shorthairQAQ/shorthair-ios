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

    private var lastReadTerminalSeq: Int {
        didSet {
            UserDefaults.standard.set(lastReadTerminalSeq, forKey: "shorthair.terminal.lastReadSeq")
        }
    }

    private var lastReadAlertTotal: Int {
        didSet {
            UserDefaults.standard.set(lastReadAlertTotal, forKey: "shorthair.terminal.lastReadAlertTotal")
        }
    }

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
        self.lastReadTerminalSeq = UserDefaults.standard.integer(forKey: "shorthair.terminal.lastReadSeq")
        self.lastReadAlertTotal = UserDefaults.standard.integer(forKey: "shorthair.terminal.lastReadAlertTotal")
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
        let since = lastReadTerminalSeq > 0 ? lastReadTerminalSeq : 0
        if let logs = try? await api.fetchLogs(category: .all, since: since, limit: 100) {
            syncTerminalAlerts(from: logs)
        }
    }

    func clearTerminalBadgeImmediately() {
        terminalAlertCount = 0
    }

    func markTerminalAlertsRead(latestSeq: Int, totalAlerts: Int) {
        if latestSeq > 0 {
            lastReadTerminalSeq = latestSeq
        }
        lastReadAlertTotal = max(0, totalAlerts)
        terminalAlertCount = 0
    }

    func syncTerminalAlerts(from response: LogsResponse) {
        let totalAlerts = (response.counts?.error ?? 0) + (response.counts?.security ?? 0)
        let seq = response.latestSeq ?? 0

        if selectedTab == .terminal {
            markTerminalAlertsRead(latestSeq: seq, totalAlerts: totalAlerts)
            return
        }

        if seq == 0 {
            lastReadTerminalSeq = 0
            lastReadAlertTotal = 0
            terminalAlertCount = 0
            return
        }

        if lastReadTerminalSeq > 0 && seq < lastReadTerminalSeq {
            lastReadTerminalSeq = 0
            lastReadAlertTotal = 0
        }

        if lastReadTerminalSeq > 0 && seq <= lastReadTerminalSeq {
            terminalAlertCount = 0
            return
        }

        if lastReadTerminalSeq > 0 {
            let delta = totalAlerts - lastReadAlertTotal
            if delta > 0 {
                terminalAlertCount = delta
            } else {
                let fresh = (response.list ?? []).filter {
                    $0.seq > lastReadTerminalSeq && ($0.level == "error" || $0.level == "security" || $0.cat == "security")
                }.count
                terminalAlertCount = fresh
                if fresh == 0 {
                    lastReadAlertTotal = totalAlerts
                }
            }
        } else {
            terminalAlertCount = totalAlerts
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
