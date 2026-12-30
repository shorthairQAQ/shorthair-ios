import SwiftUI

/// Native Mood Calendar + Tactile 12-Sticker Picker + Swift Charts view.
/// Syncs directly with `/api/data/moods` (GET) and `/api/admin/data/moods` (PUT).
struct MoodCalendarView: View {
    @Environment(\.colorScheme) private var colorScheme
    var appState: AppState

    enum SubMode: String, CaseIterable, Identifiable {
        case calendar = "心情日历"
        case charts = "月度统计"
        var id: String { rawValue }
    }

    @State private var subMode: SubMode = .calendar
    @State private var records: [MoodRecord] = []
    @State private var viewYear: Int = Calendar.current.component(.year, from: Date())
    @State private var viewMonth: Int = Calendar.current.component(.month, from: Date())
    @State private var selectedDateKey: String? = DateFormatters.dayKey.string(from: Date())
    @State private var isLoading = false
    @State private var isSaving = false

    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]
    private let calendarColumns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    private let stickerColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    private var todayKey: String {
        DateFormatters.dayKey.string(from: Date())
    }

    private var recordsByDate: [String: MoodRecord] {
        Dictionary(records.map { ($0.date, $0) }, uniquingKeysWith: { _, latest in latest })
    }

    private var daysInMonth: Int {
        var comps = DateComponents()
        comps.year = viewYear
        comps.month = viewMonth
        comps.day = 1
        guard let date = Calendar.current.date(from: comps),
              let range = Calendar.current.range(of: .day, in: .month, for: date) else {
            return 30
        }
        return range.count
    }

    /// Monday = 0 ... Sunday = 6 (matches mood.js `(getDay() + 6) % 7`).
    private var leadingBlanks: Int {
        var comps = DateComponents()
        comps.year = viewYear
        comps.month = viewMonth
        comps.day = 1
        guard let date = Calendar.current.date(from: comps) else { return 0 }
        let weekday = Calendar.current.component(.weekday, from: date) // 1 = Sun, 2 = Mon...
        return (weekday + 5) % 7
    }

    private var monthPoints: [MoodDayPoint] {
        let map = recordsByDate
        var pts: [MoodDayPoint] = []
        for day in 1...daysInMonth {
            let key = dateKey(year: viewYear, month: viewMonth, day: day)
            if let rec = map[key], let sticker = MoodStickerCatalog.sticker(for: rec.mood) {
                pts.append(MoodDayPoint(day: day, sticker: sticker))
            }
        }
        return pts
    }

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        VStack(spacing: 0) {
            BlogTopBar(
                leading: {
                    HStack(spacing: 7) {
                        Image(systemName: "face.smiling")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(p.rose)
                        Text("心情表")
                            .font(BlogFont.serif(20, weight: .semibold))
                            .foregroundStyle(p.ink)
                    }
                    .fixedSize()
                },
                trailing: {
                    if isSaving {
                        HStack(spacing: 5) {
                            ProgressView().controlSize(.mini).tint(p.rose)
                            Text("保存中")
                                .font(.system(size: 12))
                                .foregroundStyle(p.inkMuted)
                        }
                        .fixedSize()
                    } else {
                        Button("回到今天") {
                            Haptics.light()
                            jumpToToday()
                        }
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(p.rose)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(p.sakuraSoft))
                        .buttonStyle(.plain)
                        .fixedSize()
                    }
                }
            )

            ScrollView {
                VStack(spacing: 14) {
                    // Top segmented switcher
                    Picker("视图", selection: $subMode) {
                        ForEach(SubMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)

                    // Quick Check-in Banner if today has no mood yet
                    if recordsByDate[todayKey] == nil && subMode == .calendar {
                        todayPromptBanner(p: p)
                    }

                    // Month Header (shared between Calendar & Charts)
                    monthHeaderCard(p: p)

                    if subMode == .calendar {
                        calendarCard(p: p)

                        if let selectedDateKey {
                            stickerPickerCard(for: selectedDateKey, p: p)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    } else {
                        MoodChartsView(
                            year: viewYear,
                            month: viewMonth,
                            daysInMonth: daysInMonth,
                            points: monthPoints
                        )
                    }

                    Spacer(minLength: 110)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .refreshable {
                await loadMoods()
            }
        }
        .background {
            BlogBackgroundView(snowfallEnabled: appState.snowfallEnabled)
        }
        .task {
            if records.isEmpty {
                await loadMoods()
            }
        }
    }

    // MARK: - Sections

    private func todayPromptBanner(p: BlogPalette) -> some View {
        Button {
            Haptics.medium()
            jumpToToday()
        } label: {
            HStack(spacing: 12) {
                Image("mood-06")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("今天还没有打卡心情哦")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                    Text("点下方挑一张贴纸记录此刻")
                        .font(.system(size: 12))
                        .foregroundStyle(p.inkMuted)
                }
                Spacer()
                Text("去打卡")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(p.roseButtonGradient))
            }
            .blogPaperCard(cornerRadius: 16, padding: 13)
        }
        .buttonStyle(.plain)
    }

    private func monthHeaderCard(p: BlogPalette) -> some View {
        HStack {
            Button {
                Haptics.selection()
                shiftMonth(-1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(p.moodInk)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(p.cardSubBg))
            }
            .buttonStyle(.plain)

            Spacer()

            VStack(spacing: 2) {
                Text("\(viewMonth)月")
                    .font(BlogFont.serif(22, weight: .bold))
                    .foregroundStyle(p.ink)
                Text("\(viewYear)年 · 已记 \(monthPoints.count) 天")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(p.moodMuted)
            }

            Spacer()

            Button {
                Haptics.selection()
                shiftMonth(1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(p.moodInk)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(p.cardSubBg))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(p.moodPaperBg)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(p.cardBorder, lineWidth: 1))
        )
    }

    private func calendarCard(p: BlogPalette) -> some View {
        let map = recordsByDate
        return VStack(spacing: 10) {
            // Weekday headers
            LazyVGrid(columns: calendarColumns, spacing: 4) {
                ForEach(weekdays, id: \.self) { wd in
                    Text(wd)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(p.moodMuted)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 6)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(p.moodMuted.opacity(0.24))
                    .frame(height: 1)
            }

            // Days Grid
            LazyVGrid(columns: calendarColumns, spacing: 8) {
                ForEach(0..<leadingBlanks, id: \.self) { idx in
                    Color.clear
                        .frame(height: 54)
                        .id("blank-\(idx)")
                }

                ForEach(1...daysInMonth, id: \.self) { day in
                    let key = dateKey(year: viewYear, month: viewMonth, day: day)
                    let isToday = key == todayKey
                    let isFuture = key > todayKey
                    let isSelected = key == selectedDateKey
                    let sticker = map[key].flatMap { MoodStickerCatalog.sticker(for: $0.mood) }

                    Button {
                        Haptics.selection()
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            selectedDateKey = key
                        }
                    } label: {
                        VStack(spacing: 4) {
                            if isToday {
                                Text("今天")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(p.todayAmber))
                            } else {
                                Text("\(day)")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(p.moodInk.opacity(isFuture ? 0.45 : 1.0))
                                    .frame(height: 16)
                            }

                            if let sticker {
                                Image(sticker.assetName)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 28, height: 28)
                                    .transition(.scale.combined(with: .opacity))
                            } else {
                                Circle()
                                    .strokeBorder(
                                        p.moodMuted.opacity(isFuture ? 0.28 : 0.48),
                                        style: StrokeStyle(lineWidth: 1.4, dash: [3, 3])
                                    )
                                    .frame(width: 26, height: 26)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSelected ? p.sakuraSoft : Color.clear)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(isSelected ? p.sakura : Color.clear, lineWidth: 1.5)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            Text("点选任意日期即可在下方挑选心情贴纸 · 左右滑可切月")
                .font(.system(size: 11))
                .foregroundStyle(p.moodMuted)
                .padding(.top, 4)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(p.moodPaperBg)
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(p.cardBorder, lineWidth: 1))
                .shadow(color: p.shadowColor, radius: 10, x: 0, y: 4)
        )
        .gesture(
            DragGesture(minimumDistance: 36)
                .onEnded { val in
                    if abs(val.translation.width) > abs(val.translation.height) * 1.4 {
                        Haptics.selection()
                        withAnimation(.easeInOut(duration: 0.2)) {
                            shiftMonth(val.translation.width < 0 ? 1 : -1)
                        }
                    }
                }
        )
    }

    private func stickerPickerCard(for key: String, p: BlogPalette) -> some View {
        let currentMoodId = recordsByDate[key]?.mood
        let parts = key.split(separator: "-")
        let label = parts.count == 3
            ? "\(Int(parts[1]) ?? viewMonth)月\(Int(parts[2]) ?? 1)日"
            : key

        return VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(label) · 挑一张贴纸")
                        .font(BlogFont.serif(16.5, weight: .semibold))
                        .foregroundStyle(p.ink)
                    if let currentMoodId, let st = MoodStickerCatalog.sticker(for: currentMoodId) {
                        Text("当前：\(st.name)（开心指数 \(st.score)/10）")
                            .font(.system(size: 12))
                            .foregroundStyle(p.rose)
                    } else {
                        Text("点击贴纸立即同步到博客心情表")
                            .font(.system(size: 12))
                            .foregroundStyle(p.inkMuted)
                    }
                }

                Spacer()

                if currentMoodId != nil {
                    Button(role: .destructive) {
                        clearMood(for: key)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.system(size: 11.5))
                            Text("清除")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .foregroundStyle(p.danger)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(p.danger.opacity(0.11)))
                    }
                    .buttonStyle(.plain)
                }
            }

            LazyVGrid(columns: stickerColumns, spacing: 10) {
                ForEach(MoodStickerCatalog.all) { sticker in
                    let isSelected = currentMoodId == sticker.id
                    Button {
                        applyMood(sticker.id, for: key)
                    } label: {
                        VStack(spacing: 5) {
                            Image(sticker.assetName)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 38, height: 38)
                            Text(sticker.name)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? p.rose : p.inkSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(isSelected ? p.sakuraSoft : p.cardSubBg)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .stroke(isSelected ? p.sakura : p.cardBorder, lineWidth: isSelected ? 1.6 : 1)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .blogPaperCard(cornerRadius: 18, padding: 16)
    }

    // MARK: - Actions & Networking

    private func dateKey(year: Int, month: Int, day: Int) -> String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    private func shiftMonth(_ delta: Int) {
        var total = (viewYear * 12 + (viewMonth - 1)) + delta
        if total < 0 { total = 0 }
        viewYear = total / 12
        viewMonth = (total % 12) + 1
    }

    private func jumpToToday() {
        let now = Date()
        viewYear = Calendar.current.component(.year, from: now)
        viewMonth = Calendar.current.component(.month, from: now)
        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
            selectedDateKey = todayKey
        }
    }

    private func loadMoods() async {
        isLoading = true
        do {
            records = try await appState.api.fetchMoods()
        } catch {
            appState.showToast("心情加载失败：\(error.localizedDescription)", isError: true)
        }
        isLoading = false
    }

    private func applyMood(_ moodId: String, for date: String) {
        let previous = records
        Haptics.medium()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
            if let idx = records.firstIndex(where: { $0.date == date }) {
                records[idx].mood = moodId
                records[idx].at = Date().timeIntervalSince1970 * 1000
            } else {
                records.append(MoodRecord(date: date, mood: moodId))
            }
        }
        persistRecords(fallback: previous)
    }

    private func clearMood(for date: String) {
        let previous = records
        Haptics.light()
        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
            records.removeAll { $0.date == date }
        }
        persistRecords(fallback: previous)
    }

    private func persistRecords(fallback: [MoodRecord]) {
        isSaving = true
        let snapshot = records
        Task {
            do {
                try await appState.api.saveMoods(snapshot)
                Haptics.success()
            } catch {
                records = fallback
                Haptics.error()
                appState.showToast(error.localizedDescription, isError: true)
            }
            isSaving = false
        }
    }
}
