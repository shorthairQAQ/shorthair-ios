import SwiftUI
import UIKit

/// Authentic read-only Terminal Console matching admin-logs.js & server.js:
/// - Real-time 2s incremental polling (auto-paused off-tab or in background)
/// - Live KPI strip (Uptime, Memory RSS, Errors/Warnings, Security Blocks)
/// - Category filters + search + colored monospace output
/// - Whitelisted diagnostic commands (`status`, `health`, `security`, `errors`, `help`, `clear`)
/// - Native iOS Share Sheet `.log` export
struct TerminalConsoleView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    var appState: AppState
    let isTabActive: Bool

    @State private var entries: [LogEntry] = []
    @State private var cmdBlocks: [TerminalCommandBlock] = []
    @State private var counts: LogCounts = .empty
    @State private var uptimeSec: Int = 0
    @State private var memRssMb: Double = 0
    @State private var nodeVersion: String = ""
    @State private var latestSeq: Int = 0

    @State private var activeCategory: LogCategory = .all
    @State private var searchText = ""
    @State private var liveEnabled = true
    @State private var autoScroll = true
    @State private var commandInput = ""
    @State private var commandHistory: [String] = []
    @State private var historyCursor: Int = 0
    @State private var isRunningCmd = false
    @State private var confirmClear = false
    @State private var pollPulse = false

    private let quickCommands = ["status", "health", "security", "errors", "help", "clear"]

    private var exportLogText: String {
        entries.map { item in
            let ipPart = item.ip.map { "(\($0)) " } ?? ""
            return "[\(item.formattedTime)] [\(item.level.uppercased())] \(ipPart)\(item.msg)"
        }
        .joined(separator: "\n")
    }

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        VStack(spacing: 0) {
            BlogTopBar(
                leading: {
                    HStack(spacing: 7) {
                        Image(systemName: "terminal")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(p.rose)
                        Text("终端日志")
                            .font(BlogFont.serif(20, weight: .semibold))
                            .foregroundStyle(p.ink)
                    }
                    .fixedSize()
                },
                trailing: {
                    HStack(spacing: 8) {
                        Button {
                            Haptics.light()
                            liveEnabled.toggle()
                            if liveEnabled {
                                Task { await fetchLogs(incremental: true) }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(liveEnabled ? Color(hex: 0x34D399) : p.inkMuted)
                                    .frame(width: 7, height: 7)
                                Text(liveEnabled ? "LIVE" : "暂停")
                                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(liveEnabled ? p.ok : p.inkMuted)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule().fill(liveEnabled ? p.ok.opacity(0.14) : p.cardSubBg)
                            )
                        }
                        .buttonStyle(.plain)
                        .fixedSize()

                        Menu {
                            Button {
                                autoScroll.toggle()
                            } label: {
                                Label(autoScroll ? "暂停自动滚底" : "开启自动滚底", systemImage: autoScroll ? "pause.circle" : "arrow.down.to.line")
                            }
                            Button {
                                Task {
                                    latestSeq = 0
                                    await fetchLogs(incremental: false)
                                }
                            } label: {
                                Label("全量刷新", systemImage: "arrow.clockwise")
                            }
                            if !entries.isEmpty {
                                ShareLink(item: exportLogText) {
                                    Label("导出 .log 文本", systemImage: "square.and.arrow.up")
                                }
                            }
                            Divider()
                            Button(role: .destructive) {
                                confirmClear = true
                            } label: {
                                Label("清空后端日志缓冲", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.system(size: 18))
                                .foregroundStyle(p.inkSecondary)
                                .frame(width: 34, height: 34)
                                .contentShape(Rectangle())
                        }
                    }
                }
            )

            VStack(spacing: 10) {
                // KPI Strip
                kpiStrip(p: p)

                // Category Pills + Search
                filterBar(p: p)

                // Dark Console Shell
                consoleShell()
                    .padding(.bottom, 94)
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
        }
        .background {
            BlogBackgroundView(snowfallEnabled: false)
        }
        .confirmationDialog("清空后端日志缓冲？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清空缓冲区", role: .destructive) {
                Task { await clearRemoteBuffer() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("仅清空内存缓冲展示，不会删除服务器已落盘的 app.log 历史。")
        }
        .onChange(of: isTabActive) { _, active in
            if active {
                appState.markTerminalAlertsRead(latestSeq: latestSeq, totalAlerts: counts.error + counts.security)
            }
        }
        .onChange(of: activeCategory) { _, _ in
            latestSeq = 0
            Task { await fetchLogs(incremental: false) }
        }
        .onChange(of: searchText) { _, _ in
            latestSeq = 0
            Task {
                try? await Task.sleep(for: .milliseconds(220))
                await fetchLogs(incremental: false)
            }
        }
        .task(id: "\(isTabActive)-\(liveEnabled)-\(scenePhase == .active)") {
            guard isTabActive, scenePhase == .active else { return }
            appState.clearTerminalBadgeImmediately()
            await fetchLogs(incremental: latestSeq > 0)
            while liveEnabled && isTabActive && scenePhase == .active && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, liveEnabled, isTabActive, scenePhase == .active else { break }
                await fetchLogs(incremental: true)
            }
        }
    }

    // MARK: - KPI & Filters

    private func kpiStrip(p: BlogPalette) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                kpiTile(title: "运行时长", value: formatUptime(uptimeSec), accent: p.ink, p: p)
                kpiTile(title: "内存 RSS", value: memRssMb > 0 ? String(format: "%.1f MB", memRssMb) : "—", accent: p.ink, p: p)
                kpiTile(
                    title: "报错/警告",
                    value: "\(counts.error + counts.warn)",
                    accent: (counts.error + counts.warn) > 0 ? p.danger : p.inkMuted,
                    p: p
                )
                kpiTile(
                    title: "安全拦截",
                    value: "\(counts.security)",
                    accent: counts.security > 0 ? p.rose : p.inkMuted,
                    p: p
                )
                kpiTile(title: "缓冲区", value: "\(counts.all)", accent: p.lavender, p: p)
            }
        }
    }

    private func kpiTile(title: String, value: String, accent: Color, p: BlogPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundStyle(p.inkMuted)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(p.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(p.cardBorder, lineWidth: 1))
        )
    }

    private func filterBar(p: BlogPalette) -> some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(LogCategory.allCases) { cat in
                        let active = activeCategory == cat
                        Button {
                            Haptics.selection()
                            activeCategory = cat
                        } label: {
                            Text(cat.label)
                                .font(.system(size: 12, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? .white : p.inkSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5.5)
                                .background(
                                    Capsule().fill(
                                        active
                                            ? AnyShapeStyle(p.roseButtonGradient)
                                            : AnyShapeStyle(p.cardBg)
                                    )
                                )
                                .overlay(Capsule().stroke(active ? Color.clear : p.cardBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5))
                    .foregroundStyle(p.inkMuted)
                TextField("过滤 IP / 路径 / 状态码 / 报错…", text: $searchText)
                    .font(.system(size: 13))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13.5))
                            .foregroundStyle(p.inkMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(p.cardBg)
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(p.cardBorder, lineWidth: 1))
            )
        }
    }

    // MARK: - Dark Terminal Shell

    private func consoleShell() -> some View {
        VStack(spacing: 0) {
            // macOS Console Chrome Header
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Circle().fill(Color(hex: 0xFF5F56)).frame(width: 9, height: 9)
                    Circle().fill(Color(hex: 0xFFBD2E)).frame(width: 9, height: 9)
                    Circle().fill(Color(hex: 0x27C93F)).frame(width: 9, height: 9)
                }

                Text("shorthair-blog · read-only \(nodeVersion.isEmpty ? "" : "(\(nodeVersion))")")
                    .font(BlogFont.mono(11, weight: .medium))
                    .foregroundStyle(Color(hex: 0x9BA6C2))
                    .lineLimit(1)

                Spacer()

                HStack(spacing: 5) {
                    Circle()
                        .fill(liveEnabled ? Color(hex: 0x6EE7B7) : Color(hex: 0x94A3B8))
                        .frame(width: 6, height: 6)
                        .opacity(liveEnabled && pollPulse ? 0.35 : 1.0)
                    Text(liveEnabled ? "2s" : "PAUSED")
                        .font(BlogFont.mono(10, weight: .bold))
                        .foregroundStyle(liveEnabled ? Color(hex: 0x6EE7B7) : Color(hex: 0x94A3B8))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color(hex: 0x171B27))

            // Monospace Output Stream
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        if entries.isEmpty && cmdBlocks.isEmpty {
                            Text("暂无匹配的日志记录（可点下方 status 或 help 查看诊断信息）")
                                .font(BlogFont.mono(12))
                                .foregroundStyle(Color(hex: 0x7C87A6))
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 44)
                        } else {
                            ForEach(entries) { entry in
                                logRow(entry)
                                    .id("log-\(entry.seq)")
                            }
                            ForEach(cmdBlocks) { blk in
                                cmdBlockView(blk)
                                    .id("cmd-\(blk.id.uuidString)")
                            }
                        }
                        Color.clear
                            .frame(height: 1)
                            .id("terminal-bottom")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: entries.last?.seq) { _, _ in
                    if autoScroll {
                        withAnimation(.easeOut(duration: 0.16)) {
                            proxy.scrollTo("terminal-bottom", anchor: .bottom)
                        }
                    }
                }
                .onChange(of: cmdBlocks.count) { _, _ in
                    withAnimation(.easeOut(duration: 0.16)) {
                        proxy.scrollTo("terminal-bottom", anchor: .bottom)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(hex: 0x11131B))

            // Quick Whitelisted Command Chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text("诊断:")
                        .font(BlogFont.mono(11))
                        .foregroundStyle(Color(hex: 0x7C87A6))
                    ForEach(quickCommands, id: \.self) { cmd in
                        Button {
                            runCommand(cmd)
                        } label: {
                            Text(cmd)
                                .font(BlogFont.mono(11.5, weight: .medium))
                                .foregroundStyle(Color(hex: 0xCBD5E1))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.white.opacity(0.06))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }
            .background(Color(hex: 0x171B27))
            .overlay(alignment: .top) {
                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.8)
            }

            // Prompt Command Input Row
            HStack(spacing: 7) {
                Text("shorthair@blog:~$")
                    .font(BlogFont.mono(11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x86EFAC))
                    .lineLimit(1)

                TextField("help / status / security", text: $commandInput)
                    .font(BlogFont.mono(12.5))
                    .foregroundStyle(Color(hex: 0xF1F5F9))
                    .tint(Color(hex: 0x86EFAC))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .submitLabel(.send)
                    .onSubmit {
                        let raw = commandInput
                        commandInput = ""
                        runCommand(raw)
                    }

                if !commandHistory.isEmpty {
                    Button {
                        stepHistory(-1)
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x94A3B8))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    let raw = commandInput
                    commandInput = ""
                    runCommand(raw)
                } label: {
                    if isRunningCmd {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(.white)
                            .frame(width: 34, height: 26)
                    } else {
                        Text("运行")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(hex: 0xE2E8F0))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.white.opacity(0.11))
                            )
                    }
                }
                .disabled(isRunningCmd || commandInput.trimmingCharacters(in: .whitespaces).isEmpty)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(Color(hex: 0x0F1119))
            .overlay(alignment: .top) {
                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.25), radius: 14, x: 0, y: 6)
    }

    private func logRow(_ entry: LogEntry) -> some View {
        let rowBg: Color = {
            if entry.level == "error" { return Color(hex: 0xF43F5E, alpha: 0.12) }
            if entry.level == "security" || entry.cat == "security" { return Color(hex: 0xEC4899, alpha: 0.13) }
            return Color.clear
        }()
        let msgColor: Color = {
            if entry.level == "error" { return Color(hex: 0xFECDD3) }
            if entry.level == "security" || entry.cat == "security" { return Color(hex: 0xFBCFE8) }
            if entry.level == "warn" { return Color(hex: 0xFDE68A) }
            return Color(hex: 0xE2E8F0)
        }()

        return HStack(alignment: .top, spacing: 6) {
            Text(entry.formattedTime)
                .font(BlogFont.mono(10.5))
                .foregroundStyle(Color(hex: 0x6B7694))
                .fixedSize()

            tagPill(entry.tagLabel)

            VStack(alignment: .leading, spacing: 1) {
                if let ip = entry.ip, !ip.isEmpty {
                    Text(ip)
                        .font(BlogFont.mono(10.5, weight: .medium))
                        .foregroundStyle(Color(hex: 0x86EFAC))
                }
                Text(entry.msg)
                    .font(BlogFont.mono(11.5))
                    .foregroundStyle(msgColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3.5)
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(rowBg))
        .contextMenu {
            Button {
                UIPasteboard.general.string = "[\(entry.formattedTime)] [\(entry.tagLabel)] \(entry.ip ?? "") \(entry.msg)"
                Haptics.light()
                appState.showToast("已复制日志行")
            } label: {
                Label("复制此行", systemImage: "doc.on.doc")
            }
        }
    }

    private func cmdBlockView(_ blk: TerminalCommandBlock) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(DateFormatters.logTime.string(from: blk.ts))
                    .font(BlogFont.mono(10.5))
                    .foregroundStyle(Color(hex: 0x6B7694))
                tagPill("CMD")
                Text("$ \(blk.cmd)")
                    .font(BlogFont.mono(11.5, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x93C5FD))
            }
            ForEach(Array(blk.lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(BlogFont.mono(11.5))
                    .foregroundStyle(blk.allowed ? Color(hex: 0xCBD5E1) : Color(hex: 0xFDE68A))
                    .padding(.leading, 12)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(hex: 0x6366F1, alpha: 0.08))
        )
    }

    private func tagPill(_ tag: String) -> some View {
        let (bg, fg): (Color, Color) = {
            switch tag {
            case "ERR": return (Color(hex: 0xF43F5E, alpha: 0.28), Color(hex: 0xFDA4AF))
            case "SEC": return (Color(hex: 0xEC4899, alpha: 0.30), Color(hex: 0xF9A8D4))
            case "WRN": return (Color(hex: 0xF59E0B, alpha: 0.24), Color(hex: 0xFCD34D))
            case "SYS": return (Color(hex: 0x38BDF8, alpha: 0.22), Color(hex: 0x7DD3FC))
            case "CMD": return (Color(hex: 0x6366F1, alpha: 0.30), Color(hex: 0xC7D2FE))
            default:    return (Color(hex: 0x94A3B8, alpha: 0.20), Color(hex: 0xCBD5E1))
            }
        }()
        return Text(tag)
            .font(BlogFont.mono(9.5, weight: .bold))
            .foregroundStyle(fg)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(bg))
            .fixedSize()
    }

    // MARK: - Networking & Commands

    private func fetchLogs(incremental: Bool) async {
        do {
            let res = try await appState.api.fetchLogs(
                category: activeCategory,
                query: searchText,
                since: incremental ? latestSeq : 0,
                limit: 300
            )
            withAnimation(.easeInOut(duration: 0.25)) {
                pollPulse.toggle()
            }
            if let c = res.counts {
                counts = c
            }
            if let up = res.uptimeSec { uptimeSec = up }
            if let rss = res.memRssMb { memRssMb = rss }
            if let nv = res.nodeVersion { nodeVersion = nv }
            let incoming = res.list ?? []
            if incremental && latestSeq > 0 {
                if !incoming.isEmpty {
                    entries = Array((entries + incoming).suffix(400))
                }
            } else {
                entries = incoming
            }
            if let seq = res.latestSeq {
                latestSeq = seq
            }
            if isTabActive {
                appState.markTerminalAlertsRead(latestSeq: latestSeq, totalAlerts: counts.error + counts.security)
            } else {
                appState.syncTerminalAlerts(from: res)
            }
        } catch {
            if !incremental {
                appState.showToast("日志获取失败：\(error.localizedDescription)", isError: true)
            }
        }
    }

    private func runCommand(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Haptics.light()

        commandHistory.append(trimmed)
        if commandHistory.count > 30 { commandHistory.removeFirst() }
        historyCursor = commandHistory.count

        if trimmed.lowercased() == "clear" {
            entries.removeAll()
            cmdBlocks.removeAll()
            appState.markTerminalAlertsRead(latestSeq: latestSeq, totalAlerts: counts.error + counts.security)
            return
        }

        isRunningCmd = true
        Task {
            do {
                let res = try await appState.api.runLogCommand(trimmed)
                let blk = TerminalCommandBlock(
                    ts: Date(),
                    cmd: trimmed,
                    allowed: res.allowed ?? true,
                    lines: res.lines ?? []
                )
                cmdBlocks.append(blk)
                if cmdBlocks.count > 20 { cmdBlocks.removeFirst() }
            } catch {
                appState.showToast("诊断命令失败：\(error.localizedDescription)", isError: true)
            }
            isRunningCmd = false
        }
    }

    private func stepHistory(_ delta: Int) {
        guard !commandHistory.isEmpty else { return }
        historyCursor = min(max(0, historyCursor + delta), commandHistory.count - 1)
        commandInput = commandHistory[historyCursor]
        Haptics.selection()
    }

    private func clearRemoteBuffer() async {
        do {
            try await appState.api.clearLogs()
            Haptics.success()
            entries.removeAll()
            cmdBlocks.removeAll()
            latestSeq = 0
            counts = .empty
            appState.markTerminalAlertsRead(latestSeq: 0, totalAlerts: 0)
            await fetchLogs(incremental: false)
            appState.showToast("日志缓冲已清空")
        } catch {
            Haptics.error()
            appState.showToast(error.localizedDescription, isError: true)
        }
    }

    private func formatUptime(_ seconds: Int) -> String {
        guard seconds > 0 else { return "—" }
        let d = seconds / 86400
        let h = (seconds % 86400) / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if d > 0 { return "\(d)天\(h)时" }
        if h > 0 { return "\(h)时\(m)分" }
        return "\(m)分\(s)秒"
    }
}
