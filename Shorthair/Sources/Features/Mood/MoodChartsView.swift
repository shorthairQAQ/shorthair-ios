import Charts
import SwiftUI

struct MoodDayPoint: Identifiable {
    var id: Int { day }
    let day: Int
    let sticker: MoodSticker
}

struct MoodBarGroup: Identifiable {
    var id: String { name }
    let name: String
    let count: Int
    let avgScore: Double
    let representativeAsset: String
}

/// Native iOS Swift Charts analytics mirroring mood.js:
/// 1. Monthly summary KPI strip (logged days, average happiness, top mood)
/// 2. Horizontal Bar Chart sorted by happiness score (cool slate -> sakura pink)
/// 3. Smooth Happiness Curve Line + Area Chart across the month (1...10)
struct MoodChartsView: View {
    @Environment(\.colorScheme) private var colorScheme

    let year: Int
    let month: Int
    let daysInMonth: Int
    let points: [MoodDayPoint]

    private var barGroups: [MoodBarGroup] {
        var bucket: [String: (count: Int, scoreSum: Double, stickerCounts: [String: Int])] = [:]
        for pt in points {
            let name = pt.sticker.name
            var cur = bucket[name] ?? (0, 0, [:])
            cur.count += 1
            cur.scoreSum += Double(pt.sticker.score)
            cur.stickerCounts[pt.sticker.assetName, default: 0] += 1
            bucket[name] = cur
        }
        return bucket.map { name, info in
            let topAsset = info.stickerCounts.max(by: { $0.value < $1.value })?.key ?? "mood-06"
            return MoodBarGroup(
                name: name,
                count: info.count,
                avgScore: info.scoreSum / Double(max(info.count, 1)),
                representativeAsset: topAsset
            )
        }
        .sorted {
            if $0.avgScore != $1.avgScore { return $0.avgScore > $1.avgScore }
            return $0.count > $1.count
        }
    }

    private var averageScore: Double {
        guard !points.isEmpty else { return 0 }
        let sum = points.reduce(0) { $0 + $1.sticker.score }
        return Double(sum) / Double(points.count)
    }

    private var topMood: MoodBarGroup? {
        barGroups.max(by: { $0.count < $1.count })
    }

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        if points.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(p.inkMuted)
                Text("\(String(year))年\(month)月还没有心情记录～")
                    .font(.system(size: 14.5))
                    .foregroundStyle(p.inkMuted)
                Text("切回「日历」点选日期贴上贴纸，这里会自动生成本月曲线")
                    .font(.system(size: 12.5))
                    .foregroundStyle(p.inkMuted.opacity(0.8))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
            .blogPaperCard(cornerRadius: 18, padding: 20)
        } else {
            VStack(spacing: 14) {
                // Summary Strip
                HStack(spacing: 10) {
                    summaryPill(
                        label: "本月打卡",
                        value: "\(points.count) 天",
                        sub: "覆盖 \(Int(round(Double(points.count) / Double(max(daysInMonth, 1)) * 100)))%",
                        p: p
                    )
                    summaryPill(
                        label: "开心均值",
                        value: String(format: "%.1f", averageScore),
                        sub: "满分 10.0",
                        p: p
                    )
                    if let top = topMood {
                        VStack(spacing: 4) {
                            Text("最常出现")
                                .font(.system(size: 11))
                                .foregroundStyle(p.inkMuted)
                            HStack(spacing: 5) {
                                Image(top.representativeAsset)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 22, height: 22)
                                Text(top.name)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(p.ink)
                            }
                            Text("\(top.count) 天")
                                .font(.system(size: 11))
                                .foregroundStyle(p.rose)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(p.cardBg)
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.cardBorder, lineWidth: 1))
                        )
                    }
                }

                // Happiness Index Line + Area Chart
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("开心指数走势")
                            .font(BlogFont.serif(16.5, weight: .semibold))
                            .foregroundStyle(p.ink)
                        Spacer()
                        Text("\(month)月 · 1~10 分")
                            .font(.system(size: 11.5))
                            .foregroundStyle(p.inkMuted)
                    }

                    Chart(points) { pt in
                        AreaMark(
                            x: .value("日期", pt.day),
                            yStart: .value("基线", 1),
                            yEnd: .value("指数", pt.sticker.score)
                        )
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(
                                colors: [p.rose.opacity(0.32), p.rose.opacity(0.03)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("日期", pt.day),
                            y: .value("指数", pt.sticker.score)
                        )
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(p.sakura)

                        PointMark(
                            x: .value("日期", pt.day),
                            y: .value("指数", pt.sticker.score)
                        )
                        .symbolSize(34)
                        .foregroundStyle(p.rose)
                    }
                    .chartXScale(domain: 1...max(daysInMonth, 2))
                    .chartYScale(domain: 1...10)
                    .chartYAxis {
                        AxisMarks(values: [1, 3, 5, 7, 9]) { _ in
                            AxisGridLine(stroke: StrokeStyle(lineWidth: 0.7, dash: [3, 3]))
                                .foregroundStyle(p.hairline)
                            AxisValueLabel()
                                .font(.system(size: 10.5))
                                .foregroundStyle(p.inkMuted)
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: [1, 5, 10, 15, 20, 25, daysInMonth]) { value in
                            AxisValueLabel {
                                if let d = value.as(Int.self) {
                                    Text("\(d)日")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(p.inkMuted)
                                }
                            }
                        }
                    }
                    .frame(height: 190)
                }
                .blogPaperCard(cornerRadius: 18, padding: 16)

                // Mood Distribution Horizontal Bars
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("心情分布排行")
                            .font(BlogFont.serif(16.5, weight: .semibold))
                            .foregroundStyle(p.ink)
                        Spacer()
                        Text("按开心指数由高到低")
                            .font(.system(size: 11.5))
                            .foregroundStyle(p.inkMuted)
                    }

                    let maxDays = max(barGroups.map(\.count).max() ?? 1, 1)
                    VStack(spacing: 11) {
                        ForEach(barGroups) { row in
                            HStack(spacing: 10) {
                                Image(row.representativeAsset)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 26, height: 26)

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(row.name)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(p.ink)
                                    Text(String(format: "指数 %.1f", row.avgScore))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(p.inkMuted)
                                }
                                .frame(width: 58, alignment: .leading)

                                GeometryReader { geo in
                                    let ratio = CGFloat(row.count) / CGFloat(maxDays)
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(p.cardSubBg)
                                            .frame(height: 10)
                                        Capsule()
                                            .fill(scoreColor(row.avgScore))
                                            .frame(width: max(14, geo.size.width * ratio), height: 10)
                                    }
                                    .frame(maxHeight: .infinity)
                                }
                                .frame(height: 22)

                                Text("\(row.count) 天")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .foregroundStyle(p.inkSecondary)
                                    .frame(width: 36, alignment: .trailing)
                            }
                        }
                    }
                }
                .blogPaperCard(cornerRadius: 18, padding: 16)
            }
        }
    }

    private func summaryPill(label: String, value: String, sub: String, p: BlogPalette) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(p.inkMuted)
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(p.ink)
            Text(sub)
                .font(.system(size: 11))
                .foregroundStyle(p.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(p.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(p.cardBorder, lineWidth: 1))
        )
    }

    /// Exact color interpolation matching mood.js `mixColor([176,190,212], [255,140,180], t)`.
    private func scoreColor(_ score: Double) -> Color {
        let t = min(max((score - 1.0) / 9.0, 0.0), 1.0)
        let r = (176.0 + (255.0 - 176.0) * t) / 255.0
        let g = (190.0 + (140.0 - 190.0) * t) / 255.0
        let b = (212.0 + (180.0 - 212.0) * t) / 255.0
        return Color(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}
