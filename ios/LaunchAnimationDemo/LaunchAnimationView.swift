import CoreGraphics
import Foundation
#if !HEADLESS_VIDEO_RENDER && canImport(SwiftUI)
import SwiftUI
#endif
#if !HEADLESS_VIDEO_RENDER && canImport(UIKit)
import UIKit
#endif

/// Pure CoreGraphics renderer replicating `Video Project 8.mp4` 1:1.
/// Shared by both the iOS app (`LaunchAnimationView`) and headless 60fps video verification.
public enum LaunchAnimationRenderer {
    public struct RGB {
        public let r: CGFloat
        public let g: CGFloat
        public let b: CGFloat
        public var cgColor: CGColor {
            CGColor(red: r / 255.0, green: g / 255.0, blue: b / 255.0, alpha: 1.0)
        }
    }

    public enum Palette {
        public static let cream  = RGB(r: 0xF3, g: 0xEC, b: 0xE1) // #F3ECE1
        public static let navy   = RGB(r: 0x12, g: 0x18, b: 0x33) // #121833
        public static let red    = RGB(r: 0xE5, g: 0x46, b: 0x2B) // #E5462B
        public static let yellow = RGB(r: 0xF3, g: 0xB4, b: 0x3D) // #F3B43D
        public static let teal   = RGB(r: 0x1C, g: 0xA1, b: 0x98) // #1CA198
        public static let blue   = RGB(r: 0x2D, g: 0x58, b: 0xE8) // #2D58E8
        public static let cycle: [RGB] = [teal, blue, red, yellow]
    }

    // Keyframe sample times (seconds = frame / 30.0) measured directly from Video Project 8.mp4:
    // frames: [98, 102, 105, 110, 115, 120, 125, 130, 135, 145, 160, 175, 180, 185, 190, 195, 198]
    private static let keyTimes: [Double] = [
        3.2667, 3.4000, 3.5000, 3.6667, 3.8333, 4.0000, 4.1667, 4.3333,
        4.5000, 4.8333, 5.3333, 5.8333, 6.0000, 6.1667, 6.3333, 6.5000, 6.6000
    ]

    private struct KeyedRing {
        let radius: CGFloat
        let strokeWidth: CGFloat
        let color: RGB
        /// Unwrapped start angles (deg) at each keyTime
        let starts: [Double]
        /// Sweep spans (deg) at each keyTime (0 = invisible, 360 = closed)
        let spans: [Double]
    }

    // Center cluster (960, 540) in 1920x1080 reference space
    private static let centerRings: [KeyedRing] = [
        KeyedRing(
            radius: 71.5, strokeWidth: 28, color: Palette.cream,
            starts: [11, 19, 28, 40, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54],
            spans:  [10, 139, 213, 299, 344, 360, 360, 360, 360, 360, 360, 360, 360, 360, 360, 360, 360]
        ),
        KeyedRing(
            radius: 128.0, strokeWidth: 28, color: Palette.red,
            starts: [88, 95, 102, 114, 127, 139, 150, 163, 174, 197, 203, 169, 157, 150, 145, 142, 140],
            spans:  [0, 39, 122, 221, 277, 304, 312, 312, 313, 313, 314, 320, 352, 360, 360, 360, 360]
        ),
        KeyedRing(
            radius: 181.5, strokeWidth: 28, color: Palette.yellow,
            starts: [165, 168, 175, 185, 196, 206, 216, 227, 238, 258, 263, 233, 223, 213, 205, 200, 198],
            spans:  [0, 0, 39, 148, 215, 251, 266, 268, 268, 269, 268, 271, 302, 355, 360, 360, 360]
        ),
        KeyedRing(
            radius: 233.0, strokeWidth: 28, color: Palette.teal,
            starts: [240, 242, 248, 255, 264, 273, 282, 291, 300, 319, 324, 297, 288, 279, 271, 266, 264],
            spans:  [0, 0, 0, 79, 153, 197, 218, 224, 225, 223, 222, 224, 243, 318, 360, 360, 360]
        ),
        KeyedRing(
            radius: 286.0, strokeWidth: 29, color: Palette.blue,
            starts: [315, 318, 320, 325, 332, 340, 348, 356, 364, 376, 382, 360, 352, 345, 337, 333, 331],
            spans:  [0, 0, 0, 18, 96, 143, 168, 178, 180, 180, 181, 182, 189, 247, 343, 360, 360]
        ),
        KeyedRing(
            radius: 345.0, strokeWidth: 29, color: Palette.cream,
            starts: [30, 32, 35, 37, 40, 47, 53, 60, 67, 79, 81, 63, 57, 51, 44, 38, 36],
            spans:  [0, 0, 0, 0, 45, 92, 120, 132, 136, 138, 139, 139, 140, 172, 294, 358, 360]
        ),
        KeyedRing(
            radius: 407.5, strokeWidth: 30, color: Palette.red,
            starts: [104, 105, 106, 107, 109, 113, 118, 123, 128, 137, 140, 126, 121, 116, 111, 107, 104],
            spans:  [0, 0, 0, 0, 6, 49, 75, 89, 95, 97, 96, 96, 97, 109, 199, 333, 357]
        )
    ]

    // Left cluster (274.5, 540) in 1920x1080 reference space
    private static let leftRings: [KeyedRing] = [
        KeyedRing(
            radius: 45.5, strokeWidth: 19, color: Palette.cream,
            starts: [315, 312, 308, 298, 283, 272, 258, 250, 250, 250, 250, 250, 250, 250, 250, 250, 250],
            spans:  [0, 0, 0, 110, 239, 312, 351, 360, 360, 360, 360, 360, 360, 360, 360, 360, 360]
        ),
        KeyedRing(
            radius: 89.0, strokeWidth: 20, color: Palette.red,
            starts: [388, 386, 384, 382, 378, 367, 358, 347, 336, 316, 310, 340, 351, 358, 360, 360, 360],
            spans:  [0, 0, 0, 0, 147, 236, 285, 307, 313, 313, 313, 321, 351, 360, 360, 360, 360]
        ),
        KeyedRing(
            radius: 132.0, strokeWidth: 20, color: Palette.yellow,
            starts: [118, 116, 115, 112, 109, 101, 94, 86, 78, 63, 59, 81, 88, 96, 100, 100, 100],
            spans:  [0, 0, 0, 0, 64, 164, 223, 255, 266, 267, 267, 271, 302, 356, 360, 360, 360]
        ),
        KeyedRing(
            radius: 172.5, strokeWidth: 19, color: Palette.teal,
            starts: [200, 198, 197, 196, 195, 193, 189, 184, 179, 170, 169, 181, 186, 190, 194, 194, 194],
            spans:  [0, 0, 0, 0, 0, 96, 163, 201, 219, 223, 220, 224, 242, 319, 360, 360, 360]
        )
    ]

    // Right cluster (1639.5, 540) in 1920x1080 reference space
    private static let rightRings: [KeyedRing] = [
        KeyedRing(
            radius: 61.0, strokeWidth: 22, color: Palette.cream,
            starts: [20, 22, 27, 42, 55, 68, 82, 82, 82, 82, 82, 82, 82, 82, 82, 82, 82],
            spans:  [0, 0, 39, 189, 283, 335, 356, 360, 360, 360, 360, 360, 360, 360, 360, 360, 360]
        ),
        KeyedRing(
            radius: 121.5, strokeWidth: 23, color: Palette.red,
            starts: [98, 100, 102, 105, 114, 122, 132, 141, 150, 168, 172, 146, 137, 132, 130, 130, 130],
            spans:  [0, 0, 0, 94, 202, 268, 298, 309, 310, 310, 311, 318, 349, 360, 360, 360, 360]
        ),
        KeyedRing(
            radius: 179.5, strokeWidth: 23, color: Palette.yellow,
            starts: [158, 160, 162, 164, 169, 174, 179, 183, 188, 198, 200, 186, 182, 177, 175, 175, 175],
            spans:  [0, 0, 0, 10, 128, 202, 243, 262, 266, 265, 266, 269, 299, 353, 360, 360, 360]
        )
    ]

    public static func draw(in ctx: CGContext, size: CGSize, t: Double, includeEndWipe: Bool = true) {
        let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)

        // Part 1 grid spacing:
        // On 16:9 landscape (1920x1080), spacing = 110 -> exact 15x9 grid.
        // On portrait iPhone, scale proportionally so ~9 columns fit cleanly across width.
        let spacing: CGFloat = size.width >= size.height
            ? min(size.width / 17.4545, size.height / 9.8181)
            : size.width / 8.5

        // Part 2 reference scale (1920x1080)
        let refScale = min(size.width / 1920.0, size.height / 1080.0)

        // End wipe black cut (6.63s - 6.84s)
        if includeEndWipe && t >= 6.633 && t < 6.84 {
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            ctx.fill(CGRect(origin: .zero, size: size))
            return
        }

        // Before the center navy circle completely fills the screen (~3.37s),
        // draw the cream background + polka-dot grid + expanding navy circle.
        if t < 3.38 {
            ctx.setFillColor(Palette.cream.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
            drawDotGrid(in: ctx, size: size, center: center, spacing: spacing, t: t)
            drawCenterNavyDot(in: ctx, size: size, center: center, spacing: spacing, t: t)
        } else {
            ctx.setFillColor(Palette.navy.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
        }

        // Part 2 starts emerging at t = 3.25s ON TOP OF the expanding navy circle (seamless 1:1 transition!)
        if t >= 3.25 {
            drawConcentricClusters(in: ctx, center: center, scale: refScale, t: t)
        }

        // End yellow diagonal wipe (6.84s - 7.04s)
        if includeEndWipe && t >= 6.84 && t < 7.04 {
            drawYellowWipe(in: ctx, size: size, progress: (t - 6.84) / 0.20)
        }
    }

    // MARK: - Part 1: Polka Dot Grid (0.00s - 3.38s)

    private static func drawDotGrid(
        in ctx: CGContext,
        size: CGSize,
        center: CGPoint,
        spacing: CGFloat,
        t: Double
    ) {
        let colsHalf = Int(ceil((size.width / 2.0) / spacing)) + 1
        let rowsHalf = Int(ceil((size.height / 2.0) / spacing)) + 1

        let smallBaseR = spacing * (7.0 / 110.0)
        let coloredSeedR = spacing * (8.0 / 110.0)
        let coloredHoldR = spacing * (52.0 / 110.0) // Leaves crisp 6px gap at 110px spacing

        for row in -rowsHalf...rowsHalf {
            for col in -colsHalf...colsHalf {
                if row == 0 && col == 0 { continue }

                let pos = CGPoint(
                    x: center.x + CGFloat(col) * spacing,
                    y: center.y + CGFloat(row) * spacing
                )
                let dist = hypot(Double(col), Double(row))
                let isSmallDark = ((row + col) & 1) == 0

                // Initial radial pop-in of seed grid (0.20s - 1.15s)
                let seedStart = 0.20 + dist * 0.082
                let seedP = easeOutBack(clamp01((t - seedStart) / 0.24))
                if seedP <= 0.01 { continue }

                if isSmallDark {
                    // Pulses outward briefly when the colored wave passes (~1.15s + dist*0.062)
                    let waveT = clamp01((t - (1.16 + dist * 0.062)) / 0.44)
                    let pulse = sin(waveT * .pi) * 0.95
                    let r = smallBaseR * seedP * (1.0 + pulse)
                    // Stays visible until swallowed by the expanding center navy dot!
                    fillCircle(in: ctx, center: pos, radius: r, color: Palette.navy)
                } else {
                    let rawIdx = (col - row - 1) / 2
                    let colorIdx = ((rawIdx % 4) + 4) % 4
                    let color = Palette.cycle[colorIdx]

                    // Wave expansion (1.15s -> ~2.00s) with slight overshoot (52 -> 57 -> 52)
                    let expandStart = 1.15 + dist * 0.062
                    let expandP = easeOutBackOvershoot(clamp01((t - expandStart) / 0.38), overshoot: 2.1)

                    // Wave shrink (2.46s -> 3.00s, outer-inward)
                    let shrinkDelay = max(0.0, 7.6 - dist) * 0.036
                    let shrinkP = easeInOutCubic(clamp01((t - (2.46 + shrinkDelay)) / 0.34))

                    let grownR = lerp(Double(coloredSeedR), Double(coloredHoldR), expandP)
                    let finalR = lerp(grownR, Double(coloredSeedR), shrinkP) * seedP
                    fillCircle(in: ctx, center: pos, radius: CGFloat(max(0.0, finalR)), color: color)
                }
            }
        }
    }

    private static func drawCenterNavyDot(
        in ctx: CGContext,
        size: CGSize,
        center: CGPoint,
        spacing: CGFloat,
        t: Double
    ) {
        let baseR = spacing * (52.0 / 110.0)
        var r = Double(baseR)

        // Subtle pulse during wave peak (1.30s - 1.75s)
        if t >= 1.25 && t <= 1.75 {
            let p = sin(clamp01((t - 1.25) / 0.50) * .pi)
            r = Double(baseR) * (1.0 + 0.08 * p)
        } else if t >= 3.00 {
            // Exact swallow curve matched to f=90..101 (3.00s -> 3.37s)
            let p = clamp01((t - 3.00) / 0.37)
            let maxR = hypot(Double(size.width), Double(size.height)) * 0.58
            // Smooth exponential/cubic ramp matching 52 -> 230 (0.46) -> 570 (0.73) -> 865 (0.89) -> full
            let curve = pow(p, 2.35)
            r = lerp(Double(baseR), maxR, curve)
        }

        fillCircle(in: ctx, center: center, radius: CGFloat(r), color: Palette.navy)
    }

    // MARK: - Part 2: Concentric Clusters (3.25s - 6.60s+)

    private static func breathingScale(at t: Double) -> CGFloat {
        // Measured R5_r: 286 at 3.8s -> 300.9 (+4.8%) at 4.95s -> 286 at 6.35s
        if t <= 3.70 || t >= 6.35 { return 1.0 }
        let p = (t - 3.70) / (6.35 - 3.70)
        return 1.0 + 0.048 * CGFloat(sin(p * .pi))
    }

    private static func drawConcentricClusters(
        in ctx: CGContext,
        center: CGPoint,
        scale: CGFloat,
        t: Double
    ) {
        let breath = breathingScale(at: t)
        let s = scale * breath

        // Center cluster (dot appears 3.25s)
        drawCluster(
            in: ctx,
            origin: center,
            dotRadius: 24.0 * s,
            dotAppearTime: 3.25,
            rings: centerRings,
            scale: s,
            t: t
        )

        // Right cluster (dot appears 3.43s)
        drawCluster(
            in: ctx,
            origin: CGPoint(x: center.x + 679.5 * scale, y: center.y),
            dotRadius: 18.0 * s,
            dotAppearTime: 3.43,
            rings: rightRings,
            scale: s,
            t: t
        )

        // Left cluster (dot appears 3.60s)
        drawCluster(
            in: ctx,
            origin: CGPoint(x: center.x - 685.5 * scale, y: center.y),
            dotRadius: 17.0 * s,
            dotAppearTime: 3.60,
            rings: leftRings,
            scale: s,
            t: t
        )

        // 3 Orbiting Cream Accent Dots around Center Cluster
        drawAccentDots(in: ctx, center: center, scale: scale, t: t)
    }

    private static func drawCluster(
        in ctx: CGContext,
        origin: CGPoint,
        dotRadius: CGFloat,
        dotAppearTime: Double,
        rings: [KeyedRing],
        scale: CGFloat,
        t: Double
    ) {
        let dotP = easeOutBack(clamp01((t - dotAppearTime) / 0.22))
        if dotP > 0.01 {
            fillCircle(in: ctx, center: origin, radius: dotRadius * CGFloat(dotP), color: Palette.cream)
        }

        for ring in rings {
            let (startDeg, spanDeg) = interpolateRing(ring, at: t)
            guard spanDeg > 0.5 else { continue }

            let startRad = CGFloat(startDeg * .pi / 180.0)
            let endRad = CGFloat((startDeg + spanDeg) * .pi / 180.0)

            ctx.saveGState()
            ctx.setStrokeColor(ring.color.cgColor)
            ctx.setLineWidth(ring.strokeWidth * scale)
            ctx.setLineCap(spanDeg >= 359.5 ? .butt : .round)

            let path = CGMutablePath()
            if spanDeg >= 359.5 {
                path.addEllipse(in: CGRect(
                    x: origin.x - ring.radius * scale,
                    y: origin.y - ring.radius * scale,
                    width: ring.radius * scale * 2.0,
                    height: ring.radius * scale * 2.0
                ))
            } else {
                path.addArc(
                    center: origin,
                    radius: ring.radius * scale,
                    startAngle: startRad,
                    endAngle: endRad,
                    clockwise: false
                )
            }
            ctx.addPath(path)
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    private static func drawAccentDots(
        in ctx: CGContext,
        center: CGPoint,
        scale: CGFloat,
        t: Double
    ) {
        // Measured positions in 1920x1080 space:
        // TR: (1314, 231) at 4.0s -> (1257, 175) at 6.6s
        // L:  (510, 404) at 4.3s  -> (497, 463) at 6.6s
        // BR: (1065, 998) at 4.3s -> (1125, 978) at 6.6s
        let dots: [(start: CGPoint, end: CGPoint, appear: Double)] = [
            (CGPoint(x: 354, y: -309), CGPoint(x: 297, y: -365), 3.95),
            (CGPoint(x: -450, y: -136), CGPoint(x: -463, y: -77), 4.10),
            (CGPoint(x: 105, y: 458), CGPoint(x: 165, y: 438), 4.20)
        ]

        let orbitP = easeInOutCubic(clamp01((t - 4.00) / 2.50))
        for dot in dots {
            let popP = easeOutBack(clamp01((t - dot.appear) / 0.25))
            guard popP > 0.01 else { continue }
            let dx = dot.start.x + (dot.end.x - dot.start.x) * CGFloat(orbitP)
            let dy = dot.start.y + (dot.end.y - dot.start.y) * CGFloat(orbitP)
            let pos = CGPoint(x: center.x + dx * scale, y: center.y + dy * scale)
            fillCircle(in: ctx, center: pos, radius: 9.0 * scale * CGFloat(popP), color: Palette.cream)
        }
    }

    private static func interpolateRing(_ ring: KeyedRing, at t: Double) -> (Double, Double) {
        if t <= keyTimes[0] {
            return (ring.starts[0], ring.spans[0])
        }
        let last = keyTimes.count - 1
        if t >= keyTimes[last] {
            return (ring.starts[last], ring.spans[last])
        }
        for i in 0..<last {
            let t0 = keyTimes[i]
            let t1 = keyTimes[i + 1]
            if t >= t0 && t <= t1 {
                let raw = (t - t0) / (t1 - t0)
                // Smooth Catmull-Rom-like cubic blend across keyframes
                let p = smoothstep(raw)
                let start = lerp(ring.starts[i], ring.starts[i + 1], p)
                let span = lerp(ring.spans[i], ring.spans[i + 1], p)
                return (start, span)
            }
        }
        return (ring.starts[last], ring.spans[last])
    }

    // MARK: - End Yellow Diagonal Wipe (6.84s - 7.04s)

    private static func drawYellowWipe(in ctx: CGContext, size: CGSize, progress: Double) {
        let p = easeInOutCubic(clamp01(progress))
        let slant = size.width * 0.14
        let startX = CGFloat(lerp(0.0, Double(size.width + slant), p))
        ctx.saveGState()
        ctx.setFillColor(Palette.yellow.cgColor)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: startX - slant, y: 0))
        ctx.addLine(to: CGPoint(x: size.width + slant, y: 0))
        ctx.addLine(to: CGPoint(x: size.width + slant, y: size.height))
        ctx.addLine(to: CGPoint(x: startX, y: size.height))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    // MARK: - Math & Primitives

    private static func fillCircle(in ctx: CGContext, center: CGPoint, radius: CGFloat, color: RGB) {
        guard radius > 0.1 else { return }
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2.0,
            height: radius * 2.0
        ))
    }

    private static func clamp01(_ v: Double) -> Double { min(max(v, 0.0), 1.0) }
    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
    private static func smoothstep(_ t: Double) -> Double { t * t * (3.0 - 2.0 * t) }
    private static func easeInOutCubic(_ t: Double) -> Double {
        t < 0.5 ? 4.0 * t * t * t : 1.0 - pow(-2.0 * t + 2.0, 3.0) / 2.0
    }
    private static func easeOutBack(_ t: Double) -> Double {
        easeOutBackOvershoot(t, overshoot: 1.70158)
    }
    private static func easeOutBackOvershoot(_ t: Double, overshoot c1: Double) -> Double {
        let c3 = c1 + 1.0
        let x = t - 1.0
        return 1.0 + c3 * x * x * x + c1 * x * x
    }
}

#if !HEADLESS_VIDEO_RENDER && canImport(SwiftUI)
#if canImport(UIKit)
/// CADisplayLink-driven clock ensuring locked 60/120fps refresh on iOS devices.
final class DisplayLinkClock: ObservableObject {
    @Published var elapsed: Double = 0
    private var displayLink: CADisplayLink?
    private var startTime: CFTimeInterval = 0
    private let duration: Double
    private var finished = false
    private let onComplete: (() -> Void)?

    init(duration: Double, onComplete: (() -> Void)?) {
        self.duration = duration
        self.onComplete = onComplete
    }

    func start() {
        stop()
        startTime = CACurrentMediaTime()
        elapsed = 0
        finished = false
        let link = CADisplayLink(target: self, selector: #selector(tick))
        if #available(iOS 15.0, *) {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 60)
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = max(0, CACurrentMediaTime() - startTime)
        if dt >= duration {
            elapsed = duration
            stop()
            if !finished {
                finished = true
                onComplete?()
            }
        } else {
            elapsed = dt
        }
    }

    deinit { stop() }
}
#endif

/// SwiftUI view hosting `LaunchAnimationRenderer` at 60/120fps.
public struct LaunchAnimationView: View {
    public var includeEndWipe: Bool
    public var onComplete: (() -> Void)?

    #if canImport(UIKit)
    @StateObject private var clock: DisplayLinkClock

    public init(includeEndWipe: Bool = true, onComplete: (() -> Void)? = nil) {
        self.includeEndWipe = includeEndWipe
        self.onComplete = onComplete
        let dur = includeEndWipe ? 7.13 : 6.60
        _clock = StateObject(wrappedValue: DisplayLinkClock(duration: dur, onComplete: onComplete))
    }

    public var body: some View {
        Canvas { context, size in
            context.withCGContext { cg in
                LaunchAnimationRenderer.draw(in: cg, size: size, t: clock.elapsed, includeEndWipe: includeEndWipe)
            }
        }
        .ignoresSafeArea()
        .onAppear { clock.start() }
        .onDisappear { clock.stop() }
    }
    #else
    @State private var startDate = Date()
    @State private var didNotify = false

    public init(includeEndWipe: Bool = true, onComplete: (() -> Void)? = nil) {
        self.includeEndWipe = includeEndWipe
        self.onComplete = onComplete
    }

    public var body: some View {
        let dur = includeEndWipe ? 7.13 : 6.60
        TimelineView(.animation) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
            let t = min(elapsed, dur)
            Canvas { context, size in
                context.withCGContext { cg in
                    LaunchAnimationRenderer.draw(in: cg, size: size, t: t, includeEndWipe: includeEndWipe)
                }
            }
            .ignoresSafeArea()
            .onChange(of: elapsed >= dur) { done in
                if done && !didNotify {
                    didNotify = true
                    onComplete?()
                }
            }
        }
    }
    #endif
}

struct LaunchAnimationView_Previews: PreviewProvider {
    static var previews: some View {
        LaunchAnimationView()
    }
}
#endif
