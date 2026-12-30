import SwiftUI

/// Visual appearance preference mirroring shorthair's web blog:
/// - `paper`: 信笺白纸 + 樱花浅紫 (daytime stationery aesthetic)
/// - `winter`: 冬日雪夜 + 银山暖灯磨砂玻璃 (nighttime snow aesthetic)
/// - `system`: Follows iOS Light / Dark mode automatically
enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case paper
    case winter

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "跟随系统"
        case .paper:  return "信笺樱花"
        case .winter: return "冬日雪夜"
        }
    }

    var subtitle: String {
        switch self {
        case .system: return "日间信笺 · 夜间雪夜"
        case .paper:  return "白纸衬线 · 浅粉浅紫"
        case .winter: return "银山暖灯 · 深色磨砂"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .paper:  return .light
        case .winter: return .dark
        }
    }
}

struct BlogPalette {
    let isDark: Bool

    // Core brand accents directly matching style.css (:root) & admin.css
    let sakura: Color
    let sakuraSoft: Color
    let rose: Color
    let lavender: Color
    let lavenderSoft: Color

    // Surfaces
    let canvas: Color
    let cardBg: Color
    let cardSubBg: Color
    let cardBorder: Color
    let hairline: Color
    let shadowColor: Color

    // Typography
    let ink: Color
    let inkSecondary: Color
    let inkMuted: Color

    // Status
    let ok: Color
    let warn: Color
    let danger: Color
    let todayAmber: Color

    // Mood paper accents
    let moodPaperBg: Color
    let moodInk: Color
    let moodMuted: Color

    static func forScheme(_ scheme: ColorScheme) -> BlogPalette {
        if scheme == .dark {
            return BlogPalette(
                isDark: true,
                sakura: Color(hex: 0xF59AB9),
                sakuraSoft: Color(hex: 0xF284AE, alpha: 0.16),
                rose: Color(hex: 0xF284AE),
                lavender: Color(hex: 0xE6A1BC),
                lavenderSoft: Color(hex: 0xF284AE, alpha: 0.14),
                canvas: Color(hex: 0x101420),
                cardBg: Color(hex: 0x161B2B, alpha: 0.84),
                cardSubBg: Color(hex: 0x1D2336, alpha: 0.88),
                cardBorder: Color(hex: 0xFFF6EE, alpha: 0.13),
                hairline: Color(hex: 0xFFF6EE, alpha: 0.09),
                shadowColor: Color.black.opacity(0.42),
                ink: Color(hex: 0xFFFAF3),
                inkSecondary: Color(hex: 0xD8CED9),
                inkMuted: Color(hex: 0x988FA3),
                ok: Color(hex: 0x34D399),
                warn: Color(hex: 0xFBBF24),
                danger: Color(hex: 0xFB7185),
                todayAmber: Color(hex: 0xF7A934),
                moodPaperBg: Color(hex: 0x1B1E2E, alpha: 0.88),
                moodInk: Color(hex: 0xF5E8D9),
                moodMuted: Color(hex: 0xA89B8E)
            )
        } else {
            return BlogPalette(
                isDark: false,
                sakura: Color(hex: 0xF08CB2),
                sakuraSoft: Color(hex: 0xFAD7E6, alpha: 0.58),
                rose: Color(hex: 0xD96B95),
                lavender: Color(hex: 0xC47A98),
                lavenderSoft: Color(hex: 0xF5DCE7, alpha: 0.65),
                canvas: Color(hex: 0xF7F6F3),
                cardBg: Color.white.opacity(0.92),
                cardSubBg: Color(hex: 0xFBFAF8),
                cardBorder: Color(hex: 0x5B4A5E, alpha: 0.08),
                hairline: Color(hex: 0x5B4A5E, alpha: 0.08),
                shadowColor: Color(hex: 0x5B4A5E, alpha: 0.07),
                ink: Color(hex: 0x3D3140),
                inkSecondary: Color(hex: 0x6C5C75),
                inkMuted: Color(hex: 0x9B8A9E),
                ok: Color(hex: 0x1F8A53),
                warn: Color(hex: 0xB46917),
                danger: Color(hex: 0xC8324B),
                todayAmber: Color(hex: 0xF7A934),
                moodPaperBg: Color(hex: 0xFFFDF9, alpha: 0.96),
                moodInk: Color(hex: 0x80664D),
                moodMuted: Color(hex: 0xB39A80)
            )
        }
    }

    var primaryGradient: LinearGradient {
        LinearGradient(
            colors: isDark
                ? [Color(hex: 0xF284AE), Color(hex: 0xE674A0)]
                : [Color(hex: 0xEB7DA7), Color(hex: 0xD96B95)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// Clean, understated matte sakura-rose fill matching the iOS toggle tint (zero purple).
    var roseButtonGradient: LinearGradient {
        LinearGradient(
            colors: isDark
                ? [Color(hex: 0xF082AC), Color(hex: 0xE4729E)]
                : [Color(hex: 0xE4759F), Color(hex: 0xD5648F)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

enum BlogFont {
    static func serif(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func body(_ size: CGFloat = 16, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func mono(_ size: CGFloat = 12.5, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

/// Blog-inspired ambient background layer (soft rose-lavender stationery wash in light mode;
/// subtle blurred Ginzan Onsen winter night backdrop + optional snowfall in dark mode).
/// Strictly bounded via GeometryReader so widescreen images never expand parent layout width.
struct BlogBackgroundView: View {
    @Environment(\.colorScheme) private var colorScheme
    var snowfallEnabled: Bool = true

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if colorScheme == .dark {
                    Color(hex: 0x101420)
                    Image("WinterBackdrop")
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: 18)
                        .opacity(0.28)
                    LinearGradient(
                        colors: [
                            Color(hex: 0x101420, alpha: 0.72),
                            Color(hex: 0x14192A, alpha: 0.86),
                            Color(hex: 0x0E121D, alpha: 0.94)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    if snowfallEnabled {
                        SnowfallOverlayView()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .opacity(0.75)
                    }
                } else {
                    LinearGradient(
                        colors: [
                            Color(hex: 0xFFF8FA),
                            Color(hex: 0xF7F6F3),
                            Color(hex: 0xFDF2F6)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    RadialGradient(
                        colors: [Color(hex: 0xFAD7E6, alpha: 0.30), Color.clear],
                        center: .topTrailing,
                        startRadius: 10,
                        endRadius: 340
                    )
                    RadialGradient(
                        colors: [Color(hex: 0xF7DCE8, alpha: 0.22), Color.clear],
                        center: .bottomLeading,
                        startRadius: 10,
                        endRadius: 320
                    )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// Clean frosted top header bar replacing UIKit UINavigationBar toolbars on tabs and modal sheets.
/// Prevents text truncation and avoids unwanted glass pill wrappers around non-interactive titles.
struct BlogTopBar<Leading: View, Center: View, Trailing: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    private let leading: Leading
    private let center: Center
    private let trailing: Trailing

    init(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder center: () -> Center,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.leading = leading()
        self.center = center()
        self.trailing = trailing()
    }

    var body: some View {
        let p = BlogPalette.forScheme(colorScheme)
        ZStack {
            center
                .frame(maxWidth: .infinity)
                .allowsHitTesting(false)

            HStack(spacing: 10) {
                leading
                Spacer(minLength: 8)
                trailing
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
        .background(.ultraThinMaterial, ignoresSafeAreaEdges: .top)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(p.hairline)
                .frame(height: 0.6)
        }
    }
}

extension BlogTopBar where Center == EmptyView {
    init(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(leading: leading, center: { EmptyView() }, trailing: trailing)
    }
}

extension BlogTopBar where Trailing == EmptyView {
    init(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder center: () -> Center
    ) {
        self.init(leading: leading, center: center, trailing: { EmptyView() })
    }
}

extension BlogTopBar where Center == EmptyView, Trailing == EmptyView {
    init(@ViewBuilder leading: () -> Leading) {
        self.init(leading: leading, center: { EmptyView() }, trailing: { EmptyView() })
    }
}

struct BlogPaperCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = 16
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        let p = BlogPalette.forScheme(colorScheme)
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(p.cardBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(p.cardBorder, lineWidth: 1)
                    )
                    .shadow(color: p.shadowColor, radius: colorScheme == .dark ? 12 : 8, x: 0, y: 3)
            )
    }
}

extension View {
    func blogPaperCard(cornerRadius: CGFloat = 16, padding: CGFloat = 16) -> some View {
        modifier(BlogPaperCardModifier(cornerRadius: cornerRadius, padding: padding))
    }
}
