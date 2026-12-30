import SwiftUI

struct MomentsFeedView: View {
    @Environment(\.colorScheme) private var colorScheme
    var appState: AppState

    enum MediaFilter: String, CaseIterable, Identifiable {
        case all = "全部"
        case photos = "图文"
        case song = "音乐"
        case video = "视频"
        var id: String { rawValue }
    }

    @State private var moments: [Moment] = []
    @State private var commentsMap: [String: [SiteMomentComment]] = [:]
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var searchText = ""
    @State private var filter: MediaFilter = .all
    @State private var shownLimit = 25

    @State private var detailMoment: Moment?
    @State private var lightbox: LightboxPresentation?
    @State private var pendingDeleteMoment: Moment?

    private var avatarURL: URL? {
        appState.api.resolveURL(appState.siteSettings.avatar)
    }

    private var filteredMoments: [Moment] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return moments.filter { m in
            switch filter {
            case .all: break
            case .photos:
                if m.photoPaths.isEmpty { return false }
            case .song:
                if m.song == nil { return false }
            case .video:
                if m.playableVideoPath == nil && !m.isVideo { return false }
            }
            guard !q.isEmpty else { return true }
            let hay = [m.text, m.song?.title ?? "", m.song?.artist ?? ""]
                .joined(separator: " ")
                .lowercased()
            return hay.contains(q)
        }
    }

    private var visibleMoments: [Moment] {
        Array(filteredMoments.prefix(shownLimit))
    }

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        VStack(spacing: 0) {
            BlogTopBar(
                leading: {
                    HStack(spacing: 7) {
                        Image(systemName: colorScheme == .dark ? "snowflake" : "camera.macro")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(p.rose)
                        Text("说说")
                            .font(BlogFont.serif(20, weight: .semibold))
                            .foregroundStyle(p.ink)
                    }
                    .fixedSize()
                },
                trailing: {
                    HStack(spacing: 8) {
                        // Quick theme toggle (Sakura Paper <-> Winter Night), matching web blog navbar
                        Button {
                            Haptics.light()
                            let next: AppAppearance = (colorScheme == .dark) ? .paper : .winter
                            appState.appearance = next
                            appState.showToast(next == .paper ? "已切至信笺樱花" : "已切至冬日雪夜")
                        } label: {
                            Image(systemName: colorScheme == .dark ? "sun.max.fill" : "moon.stars.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(p.inkSecondary)
                                .frame(width: 34, height: 34)
                                .background(
                                    Circle()
                                        .fill(p.cardBg)
                                        .overlay(Circle().stroke(p.cardBorder, lineWidth: 1))
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("切换主题")

                        // Iconic WeChat Moments top-right camera compose trigger
                        Button {
                            Haptics.medium()
                            appState.showMomentComposer = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 13.5, weight: .semibold))
                                Text("发说说")
                                    .font(.system(size: 13.5, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(p.roseButtonGradient))
                            .shadow(color: p.rose.opacity(0.28), radius: 6, x: 0, y: 3)
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                    }
                }
            )

            ScrollView {
                LazyVStack(spacing: 14) {
                    // WeChat-inspired Editorial Hero Card
                    heroHeader(p: p)

                    // Search + Filter Chips
                    searchAndFilters(p: p)

                    if isLoading && moments.isEmpty {
                        VStack(spacing: 12) {
                            ProgressView()
                                .tint(p.rose)
                            Text("正在同步说说…")
                                .font(.system(size: 13.5))
                                .foregroundStyle(p.inkMuted)
                        }
                        .padding(.top, 56)
                    } else if let errorMessage, moments.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "wifi.exclamationmark")
                                .font(.system(size: 30))
                                .foregroundStyle(p.inkMuted)
                            Text(errorMessage)
                                .font(.system(size: 13.5))
                                .foregroundStyle(p.inkSecondary)
                            Button("重新加载") {
                                Task { await loadData() }
                            }
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(p.roseButtonGradient))
                        }
                        .padding(.top, 56)
                    } else if filteredMoments.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 28, weight: .light))
                                .foregroundStyle(p.inkMuted)
                            Text(searchText.isEmpty ? "还没有说说，点右上角发第一条吧" : "没有找到匹配的说说")
                                .font(.system(size: 14))
                                .foregroundStyle(p.inkMuted)
                        }
                        .padding(.top, 52)
                    } else {
                        ForEach(visibleMoments) { item in
                            MomentCardView(
                                moment: item,
                                siteComments: commentsMap[String(item.id)] ?? [],
                                avatarURL: avatarURL,
                                api: appState.api,
                                audioPlayer: appState.audioPlayer,
                                onTapPhoto: { urls, idx in
                                    lightbox = LightboxPresentation(
                                        items: urls.map { .remote($0) },
                                        initialIndex: idx
                                    )
                                },
                                onTapDetail: {
                                    detailMoment = item
                                },
                                onDelete: {
                                    pendingDeleteMoment = item
                                }
                            )
                            .onAppear {
                                if item.id == visibleMoments.last?.id && shownLimit < filteredMoments.count {
                                    shownLimit += 25
                                }
                            }
                        }

                        if shownLimit < filteredMoments.count {
                            Button {
                                shownLimit += 25
                            } label: {
                                Text("加载更多（剩余 \(filteredMoments.count - shownLimit) 条）")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(p.lavender)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 9)
                                    .background(
                                        Capsule()
                                            .fill(p.cardBg)
                                            .overlay(Capsule().stroke(p.lavender.opacity(0.4), lineWidth: 1))
                                    )
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 6)
                        }
                    }

                    Spacer(minLength: 112)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .refreshable {
                await loadData(showHaptic: true)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background {
            BlogBackgroundView(snowfallEnabled: appState.snowfallEnabled)
        }
        .sheet(item: $detailMoment) { item in
            MomentDetailSheet(
                moment: item,
                siteComments: commentsMap[String(item.id)] ?? [],
                avatarURL: avatarURL,
                api: appState.api,
                audioPlayer: appState.audioPlayer,
                onDelete: {
                    Task { await performDelete(item) }
                }
            )
        }
        .fullScreenCover(item: $lightbox) { pres in
            MediaLightboxView(presentation: pres)
        }
        .confirmationDialog(
            "删除这条说说？",
            isPresented: Binding(
                get: { pendingDeleteMoment != nil },
                set: { if !$0 { pendingDeleteMoment = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("删除", role: .destructive) {
                if let target = pendingDeleteMoment {
                    pendingDeleteMoment = nil
                    Task { await performDelete(target) }
                }
            }
            Button("取消", role: .cancel) { pendingDeleteMoment = nil }
        } message: {
            Text("删除后不可恢复。")
        }
        .onChange(of: appState.momentsRefreshToken) { _, _ in
            Task { await loadData() }
        }
        .onChange(of: appState.lastPublishedMoment) { _, published in
            guard let published else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                moments.removeAll { $0.id == published.id }
                moments.insert(published, at: 0)
            }
            appState.lastPublishedMoment = nil
        }
        .task {
            if moments.isEmpty {
                await loadData()
            }
        }
    }

    // MARK: - Header & Filters

    private func heroHeader(p: BlogPalette) -> some View {
        ZStack(alignment: .bottomLeading) {
            // Strictly width-clamped cover banner echoing blog atmosphere
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 118)
                .overlay {
                    if colorScheme == .dark {
                        Image("WinterBackdrop")
                            .resizable()
                            .scaledToFill()
                    } else {
                        LinearGradient(
                            colors: [Color(hex: 0xFFE3F0), Color(hex: 0xEFE3FF), Color(hex: 0xFFF9FB)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                }
                .overlay {
                    if colorScheme == .dark {
                        LinearGradient(
                            colors: [Color.black.opacity(0.18), Color(hex: 0x161B2B, alpha: 0.92)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                }
                .clipped()

            HStack(alignment: .center, spacing: 13) {
                CachedAsyncImage(url: avatarURL) {
                    Image("AvatarDefault")
                        .resizable()
                        .scaledToFill()
                }
                .frame(width: 56, height: 56)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 2))
                .shadow(color: p.shadowColor, radius: 8, x: 0, y: 4)

                VStack(alignment: .leading, spacing: 3) {
                    Text("shorthair 的小窝")
                        .font(BlogFont.serif(18, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text("共 \(moments.count) 条动态 · 点击任意卡片看完整记录")
                        .font(.system(size: 12))
                        .foregroundStyle(p.inkSecondary)
                }

                Spacer()

                if appState.hasSavedDraft {
                    Button {
                        Haptics.light()
                        appState.showMomentComposer = true
                    } label: {
                        Text("续写草稿")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(p.rose)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(p.sakuraSoft))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(p.cardBorder, lineWidth: 1)
        )
        .shadow(color: p.shadowColor, radius: 10, x: 0, y: 3)
    }

    private func searchAndFilters(p: BlogPalette) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 13.5))
                    .foregroundStyle(p.inkMuted)
                TextField("搜索说说正文、歌名或歌手…", text: $searchText)
                    .font(.system(size: 14))
                    .foregroundStyle(p.ink)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(p.inkMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(p.cardBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(p.cardBorder, lineWidth: 1)
                    )
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MediaFilter.allCases) { item in
                        let active = filter == item
                        Button {
                            Haptics.selection()
                            withAnimation(.easeInOut(duration: 0.18)) {
                                filter = item
                                shownLimit = 25
                            }
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? .white : p.inkSecondary)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(
                                        active
                                            ? AnyShapeStyle(p.roseButtonGradient)
                                            : AnyShapeStyle(p.cardBg)
                                    )
                                )
                                .overlay(
                                    Capsule().stroke(active ? Color.clear : p.cardBorder, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Data Loading

    private func loadData(showHaptic: Bool = false) async {
        isLoading = true
        errorMessage = nil
        do {
            async let momentsReq = appState.api.fetchMoments()
            async let commentsReq = appState.api.fetchMomentComments()
            let (fetchedMoments, fetchedComments) = try await (momentsReq, commentsReq)
            moments = fetchedMoments
            commentsMap = fetchedComments
            if showHaptic { Haptics.light() }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func performDelete(_ item: Moment) async {
        do {
            try await appState.api.deleteMoment(id: item.id)
            Haptics.success()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                moments.removeAll { $0.id == item.id }
            }
            appState.showToast("已删除说说")
        } catch {
            Haptics.error()
            appState.showToast(error.localizedDescription, isError: true)
        }
    }
}
