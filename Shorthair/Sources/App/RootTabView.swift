import SwiftUI

/// Main workspace shell with a floating frosted-glass bottom dock featuring a central
/// elevated Sakura-Lavender '+' quick-compose button (1 tap to post a moment from anywhere)
/// plus the blog-inspired floating MiniPlayerBar.
struct RootTabView: View {
    @Environment(\.colorScheme) private var colorScheme
    var appState: AppState

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        ZStack(alignment: .bottom) {
            // Keep tab views alive to preserve scroll position & state smoothly
            ZStack {
                MomentsFeedView(appState: appState)
                    .opacity(appState.selectedTab == .moments ? 1 : 0)
                    .allowsHitTesting(appState.selectedTab == .moments)

                MoodCalendarView(appState: appState)
                    .opacity(appState.selectedTab == .mood ? 1 : 0)
                    .allowsHitTesting(appState.selectedTab == .mood)

                TerminalConsoleView(appState: appState, isTabActive: appState.selectedTab == .terminal)
                    .opacity(appState.selectedTab == .terminal ? 1 : 0)
                    .allowsHitTesting(appState.selectedTab == .terminal)

                StudioSettingsView(appState: appState)
                    .opacity(appState.selectedTab == .studio ? 1 : 0)
                    .allowsHitTesting(appState.selectedTab == .studio)
            }

            // Floating MiniPlayer + Glass Dock
            VStack(spacing: 10) {
                MiniPlayerBar(audioPlayer: appState.audioPlayer, api: appState.api)
                floatingDock(p: p)
            }
            .padding(.bottom, 6)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .fullScreenCover(isPresented: Binding(
            get: { appState.showMomentComposer },
            set: { appState.showMomentComposer = $0 }
        )) {
            MomentComposerView(appState: appState) { created in
                appState.selectedTab = .moments
                appState.lastPublishedMoment = created
                appState.showToast("说说发布成功 ✨")
            }
        }
    }

    private func floatingDock(p: BlogPalette) -> some View {
        let hasDraft = appState.hasSavedDraft
        return HStack(spacing: 0) {
            dockTabButton(.moments, p: p)
            dockTabButton(.mood, p: p)

            // Central WeChat-Quick Compose Trigger (refined matte sakura-rose matching toggle tint)
            Button {
                Haptics.medium()
                appState.showMomentComposer = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        Circle()
                            .fill(p.rose)
                            .frame(width: 44, height: 44)
                            .overlay(
                                Circle()
                                    .stroke(Color.white.opacity(colorScheme == .dark ? 0.22 : 0.35), lineWidth: 0.9)
                            )
                            .shadow(color: p.rose.opacity(0.26), radius: 8, x: 0, y: 3)
                        Image(systemName: "plus")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    if hasDraft {
                        Circle()
                            .fill(p.todayAmber)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            .offset(x: 1, y: -1)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("发说说")

            dockTabButton(.terminal, badgeCount: appState.terminalAlertCount, p: p)
            dockTabButton(.studio, p: p)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule()
                        .stroke(p.cardBorder, lineWidth: 1)
                )
                .shadow(color: p.shadowColor, radius: 18, x: 0, y: 8)
        )
        .padding(.horizontal, 16)
    }

    private func dockTabButton(_ tab: MainTab, badgeCount: Int = 0, p: BlogPalette) -> some View {
        let isActive = appState.selectedTab == tab
        return Button {
            if tab == .terminal {
                appState.clearTerminalBadgeImmediately()
            }
            if appState.selectedTab != tab {
                Haptics.selection()
                withAnimation(.easeInOut(duration: 0.16)) {
                    appState.selectedTab = tab
                }
            }
        } label: {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: isActive ? tab.activeIcon : tab.icon)
                        .font(.system(size: 18, weight: isActive ? .semibold : .regular))
                        .foregroundStyle(isActive ? p.rose : p.inkMuted)
                        .frame(width: 28, height: 22)

                    if badgeCount > 0 {
                        Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(p.danger))
                            .offset(x: 9, y: -5)
                    }
                }
                Text(tab.title)
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? p.rose : p.inkMuted)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
