import SwiftUI

/// Replicates the launch animation from `Video Project 8.mp4` (~6.6s core animation + optional 0.5s end wipe).
/// Uses SwiftUI `TimelineView` + `Canvas` for 60/120fps vector rendering across iOS, iPadOS, and macOS.
public struct LaunchAnimationView: View {
    public var includeEndWipe: Bool
    public var autoPlay: Bool
    public var onComplete: (() -> Void)?

    @State private var startDate: Date = Date()
    @State private var didNotifyComplete = false

    public init(
        includeEndWipe: Bool = false,
        autoPlay: Bool = true,
        onComplete: (() -> Void)? = nil
    ) {
        self.includeEndWipe = includeEndWipe
        self.autoPlay = autoPlay
        self.onComplete = onComplete
    }

    private var totalDuration: Double {
        includeEndWipe ? 7.13 : 6.60
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !autoPlay)) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
            let t = min(elapsed, totalDuration)

            Canvas { context, size in
                render(context: &context, size: size, t: t)
            }
            .ignoresSafeArea()
            .onChange(of: elapsed >= totalDuration) { finished in
                if finished && !didNotifyComplete {
                    didNotifyComplete = true
                    onComplete?()
                }
            }
        }
        .onAppear {
            startDate = Date()
            didNotifyComplete = false
        }
    }

    // MARK: - Palette (sampled from Video Project 8.mp4)

    private enum Palette {
        static let cream  = Color(red: 0xF3 / 255.0, green: 0xEC / 255.0, blue: 0xE1 / 255.0) // #F3ECE1
        static let navy   = Color(red: 0x12 / 255.0, green: 0x18 / 255.0, blue: 0x33 / 255.0) // #121833
        static let red    = Color(red: 0xE5 / 255.0, green: 0x46 / 255.0, blue: 0x2B / 255.0) // #E5462B
        static let yellow = Color(red: 0xF3 / 255.0, green: 0xB4 / 255.0, blue: 0x3D / 255.0) // #F3B43D
        static let teal   = Color(red: 0x1C / 255.0, green: 0xA1 / 255.0, blue: 0x98 / 255.0) // #1CA198
        static let blue   = Color(red: 0x2D / 255.0, green: 0x58 / 255.0, blue: 0xE8 / 255.0) // #2D58E8

        static let cycle: [Color] = [teal, blue, red, yellow]
    }

    // MARK: - Ring Model

    private struct RingSpec {
        let radius: CGFloat
        let strokeWidth: CGFloat
        let color: Color
        let delay: Double
        let baseAngleDeg: Double
        let initialSweep: Double
        let angularSpeedDegPerSec: Double
    }

    // Measured in 1920x1080 reference space
    private static let centerRings: [RingSpec] = [
        RingSpec(radius: 71.5,  strokeWidth: 28, color: Palette.cream,  delay: 0.00, baseAngleDeg: -110, initialSweep: 0.62, angularSpeedDegPerSec: -42),
        RingSpec(radius: 128.0, strokeWidth: 28, color: Palette.red,    delay: 0.08, baseAngleDeg:  140, initialSweep: 0.52, angularSpeedDegPerSec:  36),
        RingSpec(radius: 181.5, strokeWidth: 28, color: Palette.yellow, delay: 0.16, baseAngleDeg: -165, initialSweep: 0.48, angularSpeedDegPerSec: -30),
        RingSpec(radius: 233.0, strokeWidth: 28, color: Palette.teal,   delay: 0.24, baseAngleDeg:  -95, initialSweep: 0.42, angularSpeedDegPerSec:  28),
        RingSpec(radius: 286.0, strokeWidth: 29, color: Palette.blue,   delay: 0.34, baseAngleDeg:  -20, initialSweep: 0.34, angularSpeedDegPerSec: -26),
        RingSpec(radius: 345.0, strokeWidth: 29, color: Palette.cream,  delay: 0.44, baseAngleDeg:   35, initialSweep: 0.30, angularSpeedDegPerSec:  22),
        RingSpec(radius: 407.5, strokeWidth: 30, color: Palette.red,    delay: 0.56, baseAngleDeg:  115, initialSweep: 0.22, angularSpeedDegPerSec: -18)
    ]

    private static let leftRings: [RingSpec] = [
        RingSpec(radius: 45.5,  strokeWidth: 19, color: Palette.cream,  delay: 0.00, baseAngleDeg: -70,  initialSweep: 0.58, angularSpeedDegPerSec:  40),
        RingSpec(radius: 89.0,  strokeWidth: 20, color: Palette.red,    delay: 0.10, baseAngleDeg:  120, initialSweep: 0.46, angularSpeedDegPerSec: -34),
        RingSpec(radius: 132.0, strokeWidth: 20, color: Palette.yellow, delay: 0.20, baseAngleDeg:  150, initialSweep: 0.40, angularSpeedDegPerSec:  28),
        RingSpec(radius: 172.5, strokeWidth: 19, color: Palette.teal,   delay: 0.32, baseAngleDeg: -160, initialSweep: 0.30, angularSpeedDegPerSec: -22)
    ]

    private static let rightRings: [RingSpec] = [
        RingSpec(radius: 61.0,  strokeWidth: 22, color: Palette.cream,  delay: 0.00, baseAngleDeg:  100, initialSweep: 0.58, angularSpeedDegPerSec: -38),
        RingSpec(radius: 121.5, strokeWidth: 23, color: Palette.red,    delay: 0.12, baseAngleDeg:  130, initialSweep: 0.48, angularSpeedDegPerSec:  32),
        RingSpec(radius: 179.5, strokeWidth: 23, color: Palette.yellow, delay: 0.24, baseAngleDeg: -175, initialSweep: 0.38, angularSpeedDegPerSec: -26)
    ]

    // MARK: - Main Render Pipeline

    private func render(context: inout GraphicsContext, size: CGSize, t: Double) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)

        // Reference scale: fit width gracefully on both portrait iOS and landscape macOS/iPadOS
        let refScale = min(size.width / 1920.0, size.height / 1080.0)
        // For Part 1 grid, use a generous scale so the grid feels balanced on portrait & landscape
        let gridUnit = max(size.width / 1760.0, size.height / 1080.0) * 110.0

        // Phase 1 & 2: Cream background + Polka-dot grid + Center navy expansion (0.00s - 3.40s)
        if t < 3.40 {
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.cream))
            drawDotGrid(context: &context, size: size, center: center, spacing: gridUnit, t: t)
            drawCenterTransitionDot(context: &context, size: size, center: center, spacing: gridUnit, t: t)
            return
        }

        // Optional end black cut + yellow diagonal wipe (6.63s - 7.13s)
        if includeEndWipe && t >= 6.63 && t < 6.86 {
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            return
        }

        // Phase 3: Dark navy background + Three concentric arc clusters (3.40s - 6.63s+)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.navy))
        drawConcentricClusters(context: &context, center: center, scale: refScale, t: t)

        if includeEndWipe && t >= 6.86 && t < 7.06 {
            drawYellowWipe(context: &context, size: size, progress: (t - 6.86) / 0.20)
        }
    }

    // MARK: - Part 1: Polka Dot Grid (0.00s - 3.00s)

    private func drawDotGrid(
        context: inout GraphicsContext,
        size: CGSize,
        center: CGPoint,
        spacing: CGFloat,
        t: Double
    ) {
        let colsHalf = Int(ceil((size.width / 2) / spacing)) + 1
        let rowsHalf = Int(ceil((size.height / 2) / spacing)) + 1

        // Small black dots appear radially between 0.25s and 1.15s
        // Colored circles pop radially between 1.15s and 2.00s, hold until 2.45s, shrink back by 3.00s
        let smallDotBaseRadius = spacing * (13.0 / 110.0)
        let coloredMaxRadius   = spacing * (57.0 / 110.0)

        for row in -rowsHalf...rowsHalf {
            for col in -colsHalf...colsHalf {
                if row == 0 && col == 0 { continue }

                let pos = CGPoint(
                    x: center.x + CGFloat(col) * spacing,
                    y: center.y + CGFloat(row) * spacing
                )
                let dist = hypot(Double(col), Double(row))
                let isSmallDarkDot = ((row + col) & 1) == 0

                if isSmallDarkDot {
                    // Pop-in ripple for grid dots
                    let appearStart = 0.22 + dist * 0.085
                    let appearP = easeOutBack(clamp01((t - appearStart) / 0.25))
                    // Fade/shrink slightly before navy swallow
                    let vanishP = 1.0 - easeInOutCubic(clamp01((t - 3.05) / 0.20))
                    let r = smallDotBaseRadius * appearP * vanishP
                    if r > 0.2 {
                        fillCircle(context: &context, center: pos, radius: r, color: Palette.navy)
                    }
                } else {
                    // Colored dot color formula: ((col - row - 1) / 2) mod 4
                    let rawIdx = (col - row - 1) / 2
                    let colorIdx = ((rawIdx % 4) + 4) % 4
                    let color = Palette.cycle[colorIdx]

                    // Tiny seed dot appears during 0.25s..1.15s
                    let seedStart = 0.22 + dist * 0.085
                    let seedP = easeOutCubic(clamp01((t - seedStart) / 0.22))

                    // Big wave expansion 1.15s..2.00s
                    let expandStart = 1.15 + dist * 0.065
                    let expandP = easeOutBack(clamp01((t - expandStart) / 0.36))

                    // Shrink wave 2.40s..3.00s (outside-in feel)
                    let shrinkDelay = max(0, (8.0 - dist)) * 0.03
                    let shrinkP = easeInOutCubic(clamp01((t - (2.42 + shrinkDelay)) / 0.38))

                    let radiusFactor = max(0.0, seedP * 0.14 + (expandP * (1.0 - shrinkP)) * 0.86)
                    let r = coloredMaxRadius * radiusFactor
                    if r > 0.2 {
                        fillCircle(context: &context, center: pos, radius: r, color: color)
                    }
                }
            }
        }
    }

    private func drawCenterTransitionDot(
        context: inout GraphicsContext,
        size: CGSize,
        center: CGPoint,
        spacing: CGFloat,
        t: Double
    ) {
        let initialR = spacing * (50.0 / 110.0)
        let activeR  = spacing * (56.0 / 110.0)
        let settleR  = spacing * (25.0 / 110.0)

        var r = initialR
        if t < 1.20 {
            r = initialR
        } else if t < 2.00 {
            let p = easeOutBack(clamp01((t - 1.20) / 0.30))
            r = lerp(initialR, activeR, p)
        } else if t < 2.50 {
            r = activeR
        } else if t < 3.00 {
            let p = easeInOutCubic(clamp01((t - 2.50) / 0.35))
            r = lerp(activeR, settleR, p)
        } else {
            // Rapidly expands to swallow the screen (3.00s -> 3.40s)
            let maxScreenR = hypot(size.width, size.height) * 0.6
            let p = easeInCubic(clamp01((t - 3.00) / 0.40))
            r = lerp(settleR, maxScreenR, p)
        }

        fillCircle(context: &context, center: center, radius: r, color: Palette.navy)
    }

    // MARK: - Part 2: Concentric Arcs (3.40s - 6.60s)

    private func drawConcentricClusters(
        context: inout GraphicsContext,
        center: CGPoint,
        scale: CGFloat,
        t: Double
    ) {
        // Center cluster (starts 3.40s)
        drawCluster(
            context: &context,
            origin: center,
            dotRadius: 24.0 * scale,
            rings: Self.centerRings,
            scale: scale,
            startTime: 3.40,
            t: t
        )

        // Right cluster (starts 3.50s)
        drawCluster(
            context: &context,
            origin: CGPoint(x: center.x + 679.5 * scale, y: center.y),
            dotRadius: 18.0 * scale,
            rings: Self.rightRings,
            scale: scale,
            startTime: 3.50,
            t: t
        )

        // Left cluster (starts 3.70s)
        drawCluster(
            context: &context,
            origin: CGPoint(x: center.x - 685.5 * scale, y: center.y),
            dotRadius: 17.0 * scale,
            rings: Self.leftRings,
            scale: scale,
            startTime: 3.70,
            t: t
        )

        // 3 small cream accent dots around the center cluster
        let accentDots: [(dx: CGFloat, dy: CGFloat, appearAt: Double)] = [
            (-463,  -77, 4.10),
            ( 297, -365, 4.25),
            ( 165,  438, 4.40)
        ]
        for dot in accentDots {
            let p = easeOutBack(clamp01((t - dot.appearAt) / 0.25))
            if p > 0.01 {
                let pos = CGPoint(x: center.x + dot.dx * scale, y: center.y + dot.dy * scale)
                fillCircle(context: &context, center: pos, radius: 9.0 * scale * p, color: Palette.cream)
            }
        }
    }

    private func drawCluster(
        context: inout GraphicsContext,
        origin: CGPoint,
        dotRadius: CGFloat,
        rings: [RingSpec],
        scale: CGFloat,
        startTime: Double,
        t: Double
    ) {
        let localT = t - startTime
        guard localT >= 0 else { return }

        // Center cream dot pop-in
        let dotP = easeOutBack(clamp01(localT / 0.25))
        fillCircle(context: &context, center: origin, radius: dotRadius * dotP, color: Palette.cream)

        // Arcs draw in -> orbit -> close up into full rings between 5.95s and 6.55s
        let closeProgress = easeInOutCubic(clamp01((t - 5.95) / 0.58))

        for (index, ring) in rings.enumerated() {
            let ringLocalT = localT - ring.delay
            guard ringLocalT > 0 else { continue }

            let appearP = easeOutCubic(clamp01(ringLocalT / 0.45))

            // Outermost red ring on center cluster leaves a tiny artistic gap until the very end
            let targetClosedSweep: Double = (rings.count == 7 && index == 6) ? 0.985 : 1.0
            let currentSweep = lerp(ring.initialSweep * appearP, targetClosedSweep, closeProgress)
            let startDeg = ring.baseAngleDeg + ringLocalT * ring.angularSpeedDegPerSec
            let endDeg = startDeg + currentSweep * 360.0

            var path = Path()
            path.addArc(
                center: origin,
                radius: ring.radius * scale,
                startAngle: .degrees(startDeg),
                endAngle: .degrees(endDeg),
                clockwise: false
            )

            context.stroke(
                path,
                with: .color(ring.color),
                style: StrokeStyle(
                    lineWidth: ring.strokeWidth * scale,
                    lineCap: .round
                )
            )
        }
    }

    // MARK: - Optional Yellow Diagonal Wipe (6.86s - 7.06s)

    private func drawYellowWipe(context: inout GraphicsContext, size: CGSize, progress: Double) {
        let p = easeInOutCubic(clamp01(progress))
        // Slanted yellow band sweeping off to the right
        let slant = size.width * 0.14
        let startX = lerp(0, size.width + slant, p)
        var path = Path()
        path.move(to: CGPoint(x: startX - slant, y: 0))
        path.addLine(to: CGPoint(x: size.width + slant, y: 0))
        path.addLine(to: CGPoint(x: size.width + slant, y: size.height))
        path.addLine(to: CGPoint(x: startX, y: size.height))
        path.closeSubpath()
        context.fill(path, with: .color(Palette.yellow))
    }

    // MARK: - Helpers

    private func fillCircle(
        context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        color: Color
    ) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: .color(color))
    }

    private func clamp01(_ v: Double) -> Double {
        min(max(v, 0.0), 1.0)
    }

    private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
        a + (b - a) * CGFloat(t)
    }

    private func easeOutCubic(_ t: Double) -> Double {
        let inv = 1.0 - t
        return 1.0 - inv * inv * inv
    }

    private func easeInCubic(_ t: Double) -> Double {
        t * t * t
    }

    private func easeInOutCubic(_ t: Double) -> Double {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    private func easeOutBack(_ t: Double) -> Double {
        let c1 = 1.70158
        let c3 = c1 + 1.0
        let x = t - 1.0
        return 1.0 + c3 * x * x * x + c1 * x * x
    }
}

// MARK: - Example Launch Container Usage

public struct LaunchContainerView<MainContent: View>: View {
    @State private var showMainApp = false
    private let mainContent: () -> MainContent

    public init(@ViewBuilder mainContent: @escaping () -> MainContent) {
        self.mainContent = mainContent
    }

    public var body: some View {
        ZStack {
            if showMainApp {
                mainContent()
                    .transition(.opacity)
            } else {
                LaunchAnimationView {
                    withAnimation(.easeOut(duration: 0.45)) {
                        showMainApp = true
                    }
                }
                .transition(.opacity)
            }
        }
    }
}

struct LaunchAnimationView_Previews: PreviewProvider {
    static var previews: some View {
        LaunchAnimationView()
    }
}
