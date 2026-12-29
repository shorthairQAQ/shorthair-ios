import SwiftUI

/// Lightweight deterministic snowfall canvas matching the blog's winter atmosphere.
/// Automatically respects Reduce Motion and adds zero hit-testing overhead.
struct SnowfallOverlayView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Flake {
        let seedX: Double
        let seedY: Double
        let radius: Double
        let speed: Double
        let driftAmp: Double
        let driftFreq: Double
        let opacity: Double
    }

    private let flakes: [Flake] = (0..<34).map { idx in
        let f = Double(idx + 1)
        func pseudo(_ k: Double) -> Double {
            let x = sin(f * 12.9898 + k * 78.233) * 43758.5453
            return x - floor(x)
        }
        return Flake(
            seedX: pseudo(1),
            seedY: pseudo(2),
            radius: 1.4 + pseudo(3) * 2.4,
            speed: 14.0 + pseudo(4) * 24.0,
            driftAmp: 8.0 + pseudo(5) * 16.0,
            driftFreq: 0.4 + pseudo(6) * 0.7,
            opacity: 0.22 + pseudo(7) * 0.52
        )
    }

    var body: some View {
        if reduceMotion {
            EmptyView()
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    guard size.width > 0, size.height > 0 else { return }
                    for flake in flakes {
                        let rawY = flake.seedY * size.height + t * flake.speed
                        let y = rawY.truncatingRemainder(dividingBy: size.height + 20) - 10
                        let sway = sin(t * flake.driftFreq + flake.seedX * 12.0) * flake.driftAmp
                        var x = flake.seedX * size.width + sway
                        if x < -10 { x += size.width + 20 }
                        if x > size.width + 10 { x -= size.width + 20 }

                        let rect = CGRect(
                            x: x - flake.radius,
                            y: y - flake.radius,
                            width: flake.radius * 2,
                            height: flake.radius * 2
                        )
                        context.fill(
                            Path(ellipseIn: rect),
                            with: .color(Color.white.opacity(flake.opacity))
                        )
                    }
                }
            }
            .allowsHitTesting(false)
            .ignoresSafeArea()
        }
    }
}
