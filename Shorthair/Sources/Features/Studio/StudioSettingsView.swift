import SwiftUI

struct StudioSettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    var appState: AppState

    @State private var visitCount: Int?
    @State private var userCount: Int?
    @State private var onlineCount: Int?
    @State private var serverInput = ""
    @State private var isTestingPing = false
    @State private var isSavingSite = false
    @State private var confirmLogout = false

    private let wallpapers: [(id: String, name: String)] = [
        ("ephemeral", "冬日雪夜 · Ephemeral"),
        ("snow_bus", "雪夜偶遇 · 巴士与猫"),
        ("snow_toss", "冬日抛雪 · 少女与猫"),
        ("death_blossom", "余波 · 绯梅"),
        ("sakura", "樱花晴日 · 默认")
    ]

    private let festivalModes: [(id: String, name: String)] = [
        ("auto", "自动跟随"),
        ("christmas", "圣诞降雪"),
        ("sakura", "樱花飞舞"),
        ("newyear", "新春氛围"),
        ("off", "关闭特效")
    ]

    private let cursorTrails: [(id: String, name: String)] = [
        ("auto", "跟随壁纸"),
        ("snow", "雪花轨迹"),
        ("sakura", "樱花花瓣"),
        ("plum", "绯梅轨迹"),
        ("off", "关闭")
    ]

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        NavigationStack {
            ZStack {
                BlogBackgroundView(snowfallEnabled: appState.snowfallEnabled)

                ScrollView {
                    VStack(spacing: 16) {
                        // Site Profile & Live KPIs
                        siteOverviewCard(p: p)

                        // App Appearance
                        VStack(alignment: .leading, spacing: 12) {
                            sectionTitle("应用外观", subtitle: "仿照博客信笺与冬夜磨砂风格", p: p)

                            Picker("主题", selection: Binding(
                                get: { appState.appearance },
                                set: {
                                    Haptics.selection()
                                    appState.appearance = $0
                                }
                            )) {
                                ForEach(AppAppearance.allCases) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)

                            Toggle(isOn: Binding(
                                get: { appState.snowfallEnabled },
                                set: { appState.snowfallEnabled = $0 }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("雪夜飘雪氛围")
                                        .font(.system(size: 14.5, weight: .medium))
                                        .foregroundStyle(p.ink)
                                    Text("深色 / 冬日雪夜模式下启用轻量飘雪粒子")
                                        .font(.system(size: 12))
                                        .foregroundStyle(p.inkMuted)
                                }
                            }
                            .tint(p.rose)
                        }
                        .blogPaperCard(cornerRadius: 18, padding: 16)

                        // Remote Blog Visual Controls
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                sectionTitle("博客远程视觉", subtitle: "直接修改线上网站背景与氛围", p: p)
                                Spacer()
                                if isSavingSite {
                                    ProgressView().controlSize(.small).tint(p.rose)
                                }
                            }

                            sitePickerRow(
                                label: "首页壁纸",
                                selection: appState.siteSettings.bgVideo,
                                options: wallpapers,
                                p: p
                            ) { next in
                                updateSite(patch: ["bgVideo": next])
                            }

                            Divider().overlay(p.hairline)

                            sitePickerRow(
                                label: "节日氛围",
                                selection: appState.siteSettings.festivalMode,
                                options: festivalModes,
                                p: p
                            ) { next in
                                updateSite(patch: ["festivalMode": next])
                            }

                            Divider().overlay(p.hairline)

                            sitePickerRow(
                                label: "鼠标拖尾",
                                selection: appState.siteSettings.cursorTrail,
                                options: cursorTrails,
                                p: p
                            ) { next in
                                updateSite(patch: ["cursorTrail": next])
                            }
                        }
                        .blogPaperCard(cornerRadius: 18, padding: 16)

                        // Security & Connection
                        VStack(alignment: .leading, spacing: 12) {
                            sectionTitle("安全与连接", subtitle: "钥匙串凭据与面容锁定", p: p)

                            Toggle(isOn: Binding(
                                get: { appState.biometricLockEnabled },
                                set: { appState.biometricLockEnabled = $0 }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("面容 ID / 密码解锁")
                                        .font(.system(size: 14.5, weight: .medium))
                                        .foregroundStyle(p.ink)
                                    Text("回到前台时自动锁定后台内容")
                                        .font(.system(size: 12))
                                        .foregroundStyle(p.inkMuted)
                                }
                            }
                            .tint(p.rose)

                            Divider().overlay(p.hairline)

                            Toggle(isOn: Binding(
                                get: { appState.api.autoReloginEnabled },
                                set: { appState.api.autoReloginEnabled = $0 }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("会话自动续签")
                                        .font(.system(size: 14.5, weight: .medium))
                                        .foregroundStyle(p.ink)
                                    Text("7 天 Cookie 过期时自动用钥匙串密码续期")
                                        .font(.system(size: 12))
                                        .foregroundStyle(p.inkMuted)
                                }
                            }
                            .tint(p.rose)

                            Divider().overlay(p.hairline)

                            VStack(alignment: .leading, spacing: 8) {
                                Text("服务器地址")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(p.inkSecondary)
                                HStack(spacing: 8) {
                                    TextField("https://home.shorthair.dpdns.org:8443", text: $serverInput)
                                        .font(BlogFont.mono(12.5))
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled(true)
                                        .keyboardType(.URL)
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 9)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(p.cardSubBg)
                                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(p.cardBorder, lineWidth: 1))
                                        )

                                    Button {
                                        testAndSaveServer()
                                    } label: {
                                        if isTestingPing {
                                            ProgressView().controlSize(.small).tint(.white)
                                                .frame(width: 56, height: 36)
                                        } else {
                                            Text("保存")
                                                .font(.system(size: 13.5, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .frame(width: 56, height: 36)
                                        }
                                    }
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.roseButtonGradient))
                                    .disabled(isTestingPing)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .blogPaperCard(cornerRadius: 18, padding: 16)

                        // Utilities & Sign Out
                        VStack(spacing: 10) {
                            Button {
                                Task {
                                    await ImageCache.shared.clearMemory()
                                    Haptics.light()
                                    appState.showToast("已清理图片内存缓存")
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "sparkles.rectangle.stack")
                                    Text("清理图片缓存")
                                    Spacer()
                                }
                                .font(.system(size: 14.5, weight: .medium))
                                .foregroundStyle(p.ink)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(p.cardBg)
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.cardBorder, lineWidth: 1))
                                )
                            }
                            .buttonStyle(.plain)

                            Button(role: .destructive) {
                                confirmLogout = true
                            } label: {
                                HStack {
                                    Spacer()
                                    Image(systemName: "rectangle.portrait.and.arrow.right")
                                    Text("退出管理员登录")
                                    Spacer()
                                }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(p.danger)
                                .padding(.vertical, 13)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(p.danger.opacity(0.10))
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.danger.opacity(0.24), lineWidth: 1))
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        Text("shorthair iOS Studio · 原生 SwiftUI 客户端")
                            .font(.system(size: 11.5))
                            .foregroundStyle(p.inkMuted)
                            .padding(.top, 4)

                        Spacer(minLength: 110)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .refreshable {
                    await loadStats()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    HStack(spacing: 7) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(p.rose)
                        Text("站点")
                            .font(BlogFont.serif(19, weight: .semibold))
                            .foregroundStyle(p.ink)
                    }
                }
            }
            .confirmationDialog("确定退出登录？", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("退出并清除钥匙串凭据", role: .destructive) {
                    Task { await appState.logout() }
                }
                Button("取消", role: .cancel) {}
            }
            .onAppear {
                serverInput = appState.api.baseURLString
            }
            .task {
                await loadStats()
            }
        }
    }

    private func siteOverviewCard(p: BlogPalette) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 13) {
                CachedAsyncImage(url: appState.api.resolveURL(appState.siteSettings.avatar)) {
                    Image("AvatarDefault").resizable().scaledToFill()
                }
                .frame(width: 56, height: 56)
                .clipShape(Circle())
                .overlay(Circle().stroke(p.sakura.opacity(0.65), lineWidth: 1.8))

                VStack(alignment: .leading, spacing: 3) {
                    Text("shorthair's blog")
                        .font(BlogFont.serif(18, weight: .semibold))
                        .foregroundStyle(p.ink)
                    HStack(spacing: 6) {
                        Circle().fill(p.ok).frame(width: 7, height: 7)
                        Text(URL(string: appState.api.baseURLString)?.host ?? appState.api.baseURLString)
                            .font(BlogFont.mono(11.5))
                            .foregroundStyle(p.inkMuted)
                            .lineLimit(1)
                    }
                }
                Spacer()
            }

            HStack(spacing: 10) {
                statBox(title: "累计访客", value: visitCount.map { "\($0)" } ?? "—", p: p)
                statBox(title: "注册用户", value: userCount.map { "\($0)" } ?? "—", p: p)
                statBox(title: "当前在线", value: onlineCount.map { "\($0)" } ?? "—", accent: p.ok, p: p)
            }
        }
        .blogPaperCard(cornerRadius: 18, padding: 16)
    }

    private func statBox(title: String, value: String, accent: Color? = nil, p: BlogPalette) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(accent ?? p.ink)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(p.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(p.cardSubBg)
        )
    }

    private func sectionTitle(_ title: String, subtitle: String, p: BlogPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(BlogFont.serif(16, weight: .semibold))
                .foregroundStyle(p.ink)
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(p.inkMuted)
        }
    }

    private func sitePickerRow(
        label: String,
        selection: String,
        options: [(id: String, name: String)],
        p: BlogPalette,
        onChange: @escaping (String) -> Void
    ) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(p.ink)
            Spacer()
            Menu {
                ForEach(options, id: \.id) { opt in
                    Button {
                        Haptics.selection()
                        onChange(opt.id)
                    } label: {
                        if opt.id == selection {
                            Label(opt.name, systemImage: "checkmark")
                        } else {
                            Text(opt.name)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(options.first(where: { $0.id == selection })?.name ?? selection)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(p.rose)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10.5))
                        .foregroundStyle(p.inkMuted)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func loadStats() async {
        async let siteReq = appState.api.fetchSiteSettings()
        async let visitReq = appState.api.fetchVisitStats()
        async let usersReq = appState.api.fetchUsers()
        if let s = try? await siteReq { appState.siteSettings = s }
        if let v = try? await visitReq { visitCount = v.count }
        if let u = try? await usersReq {
            userCount = u.count
            onlineCount = u.filter { $0.online == true }.count
        }
    }

    private func updateSite(patch: [String: Any]) {
        isSavingSite = true
        Task {
            do {
                let updated = try await appState.api.updateSiteSettings(patch)
                appState.siteSettings = updated
                Haptics.success()
                appState.showToast("已同步到线上博客")
            } catch {
                Haptics.error()
                appState.showToast(error.localizedDescription, isError: true)
            }
            isSavingSite = false
        }
    }

    private func testAndSaveServer() {
        let trimmed = serverInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        appState.api.baseURLString = trimmed
        isTestingPing = true
        Task {
            let ok = await appState.api.pingAdmin()
            isTestingPing = false
            if ok {
                Haptics.success()
                appState.showToast("连接正常，地址已保存")
                await loadStats()
            } else {
                Haptics.warning()
                appState.showToast("地址已保存，但管理员会话未通过校验", isError: true)
            }
        }
    }
}
