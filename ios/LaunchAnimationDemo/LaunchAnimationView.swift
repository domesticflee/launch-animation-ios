import CoreGraphics
import Foundation
#if !HEADLESS_VIDEO_RENDER && canImport(SwiftUI)
import SwiftUI
#endif
#if !HEADLESS_VIDEO_RENDER && canImport(UIKit)
import UIKit
#endif

/// Frame-accurate re-creation of `Video Project 8.mp4` (1920x1080, 30 fps, 7.13 s).
///
/// Every geometric quantity below was measured from the source frames (radial and
/// angular scans) rather than eyeballed, and the ring shape / radius / scale
/// tables are baked into `LaunchAnimationData`. The same renderer drives both the
/// iOS app and the headless 60 fps exporter used to verify parity.
///
/// Timeline
///   0.00 - 0.03  blank cream
///   0.03 - 3.43  cream field, 15x9 dot grid, expanding navy disc
///   0.26 - 1.20  grid seeds pop in, radially from the centre
///   1.20 - 2.05  colour wave: dots swell to r=56 and settle at r=51.9
///   2.43 - 3.05  dots shrink back inwards
///   2.90 - 3.43  navy disc expands and swallows the frame
///   3.23 - 6.60  three concentric ring clusters + three orbiting accent dots
///   6.63 - 6.85  hard cut to black
///   6.85 - 7.03  amber panel sweeps off to the right, revealing the rings again
public enum LaunchAnimationRenderer {

    // MARK: - Palette (sampled from the source video)

    public struct RGB {
        public let hex: UInt32
        public let r: Double
        public let g: Double
        public let b: Double

        public init(_ hex: UInt32) {
            self.hex = hex
            r = Double((hex >> 16) & 0xFF)
            g = Double((hex >> 8) & 0xFF)
            b = Double(hex & 0xFF)
        }

        /// The palette values are sRGB. Building the colour with
        /// `CGColor(red:green:blue:alpha:)` would put it in the generic RGB
        /// space (gamma 1.8) and CoreGraphics would then convert it to the
        /// output space, lifting every value - navy 18,25,51 came out as
        /// 23,35,66. Declaring the space explicitly keeps the pixels exact.
        public var cgColor: CGColor {
            let shift = LaunchAnimationRenderer.colorCompensation[hex] ?? (0, 0, 0)
            let comps: [CGFloat] = [
                CGFloat(min(255.0, r + shift.0) / 255.0),
                CGFloat(min(255.0, g + shift.1) / 255.0),
                CGFloat(min(255.0, b + shift.2) / 255.0),
                1.0
            ]
            if let exact = CGColor(colorSpace: LaunchAnimationRenderer.drawingSpace, components: comps) {
                return exact
            }
            return CGColor(red: comps[0], green: comps[1], blue: comps[2], alpha: 1.0)
        }
    }

    public static let sRGB: CGColorSpace =
        CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    /// Colour space used to build every `RGB` this renderer draws with.
    ///
    /// On device this stays sRGB, which is what the screen wants. The headless
    /// video renderer swaps it for BT.709 so the component values reach
    /// `AVAssetWriter` untouched: feeding a sRGB buffer while tagging the
    /// stream BT.709 makes the writer re-encode the transfer curve, which
    /// costs 1-3 levels per channel. That was the last systematic colour
    /// error in the export (cream lost 3 levels in green, red/blue 2).
    public static var drawingSpace: CGColorSpace = LaunchAnimationRenderer.sRGB

    /// Per-colour channel offsets, keyed by the palette hex, applied when the
    /// colour is turned into a `CGColor`. Empty on device, where the palette
    /// is what the screen should show. The video renderer fills it in with the
    /// offsets that cancel the BT.709 re-encode `AVAssetWriter` applies, so the
    /// decoded frames match the reference master exactly.
    public static var colorCompensation: [UInt32: (Double, Double, Double)] = [:]

    /// The reference master was rasterised without antialiasing: at 1080p the
    /// centre disc changes from navy to cream in a single pixel, with no
    /// half-covered pixel in between. CoreGraphics always antialiases, which
    /// leaves a 50 %-coverage pixel on every silhouette edge - the one-pixel
    /// ring that dominated the frame-by-frame diff. Turning it off here makes
    /// the edges land the way the reference does. The app keeps it on: it
    /// draws at 3x, where the smoothing is invisible and looks better.
    public static var antialiasing = true

    public static let cream = RGB(0xF3EDE1)
    public static let navy  = RGB(0x121933)
    public static let red   = RGB(0xE5462B)
    public static let amber = RGB(0xF3B43D)
    public static let teal  = RGB(0x1CA198)
    public static let blue  = RGB(0x2D58E8)

    /// 0 = cream, 1 = red, 2 = amber, 3 = teal, 4 = blue
    static let arcColors: [RGB] = [cream, red, amber, teal, blue]
    static let cellColors: [RGB] = [red, amber, teal, blue]

    public static let duration: Double = 7.1333

    // MARK: - Reference geometry (all constants below are in 1920x1080 units)

    static let refW: Double = 1920.0
    static let refH: Double = 1080.0
    static let refCX: Double = 959.5
    static let refCY: Double = 539.5
    static let pitch: Double = 110.0

    // MARK: - Timeline boundaries

    static let phase3Start = 3.2333
    static let phase1End = 3.4333
    static let blackStart = 6.6333
    static let blackEnd = 6.8450

    // MARK: - Part 1 constants

    /// Seed radius of every grid dot before the wave reaches it.
    static let seedRadius = 6.9
    static let coloredPeak = 56.3
    static let coloredRest = 51.9
    static let darkPeak = 13.0
    /// The wave crest reaches radius `dd` at `1.49 + 0.0445 * dd` seconds.
    static let peakBase = 1.49
    static let peakPerCell = 0.0445
    static let riseDuration = 0.345

    /// Normalised swell curve, fitted to per-frame radius measurements of 18 cells.
    static let riseCurve: [(Double, Double)] = [
        (0.000, 0.000), (0.125, 0.063), (0.225, 0.286), (0.275, 0.430),
        (0.375, 0.610), (0.475, 0.759), (0.575, 0.872), (0.675, 0.941),
        (0.775, 0.978), (0.900, 1.000), (1.000, 1.000)
    ]

    /// Radius of the centre navy disc, solved from the cream-area integral per frame.
    static let centerGrow: [(Double, Double)] = [
        (2.900, 52.0), (2.933, 52.5), (2.967, 53.0), (3.000, 56.5),
        (3.033, 66.3), (3.067, 85.4), (3.100, 116.9), (3.133, 163.8),
        (3.167, 229.5), (3.200, 316.9), (3.233, 429.3), (3.267, 569.4),
        (3.300, 734.0), (3.333, 872.0), (3.367, 986.0), (3.400, 1073.5),
        (3.433, 1200.0)
    ]

    // MARK: - Part 2 constants

    struct Cluster {
        let cx: Double
        let cy: Double
        let dotRadius: Double
        let dotAppear: Double
        let nominalOuter: Double
        let firstRing: Int
        let ringCount: Int
    }

    static let clusters: [Cluster] = [
        Cluster(cx: 959.5, cy: 539.5, dotRadius: 25.0, dotAppear: 3.30,
                nominalOuter: 416.0, firstRing: 0, ringCount: 7),
        Cluster(cx: 274.5, cy: 539.5, dotRadius: 17.0, dotAppear: 3.62,
                nominalOuter: 174.0, firstRing: 7, ringCount: 4),
        Cluster(cx: 1639.5, cy: 539.5, dotRadius: 19.0, dotAppear: 3.50,
                nominalOuter: 175.5, firstRing: 11, ringCount: 3)
    ]

    /// Measured against the decoded master, every ring in every cluster came
    /// out about 5% thinner than the reference, and the three centre dots
    /// 1-3 px too small. The original's ring widths are essentially constant
    /// per cluster (~27 / ~19 / ~21 px), so a single scale on the tabulated
    /// widths closes the gap without disturbing the per-frame radii.
    static let ringWidthScale = 1.05

    static let speckOrbit = 470.0
    static let speckRadius = 10.0
    static let speckStart = 3.9333
    static let speckGrow = 0.40

    // MARK: - Part 3 constants

    /// Slanted left edge of the amber panel; slope is dx per dy in device pixels.
    static let wipeSlope = 0.363
    static let wipeOffset: [(Double, Double)] = [
        (6.8450, -391.0), (6.8667, -132.0), (6.9000, 264.0), (6.9333, 770.0),
        (6.9667, 1274.0), (7.0000, 1670.0), (7.0333, 2170.0), (7.1000, 2600.0)
    ]

    // MARK: - Entry point

    public static func draw(in ctx: CGContext, size: CGSize, t: Double, includeEndWipe: Bool = true) {
        let w = Double(size.width)
        let h = Double(size.height)
        let scale = min(w / refW, h / refH)
        let ox = w * 0.5 - refW * 0.5 * scale
        let oy = h * 0.5 - refH * 0.5 * scale
        let frame = CGRect(x: 0, y: 0, width: size.width, height: size.height)

        ctx.setShouldAntialias(antialiasing)
        ctx.setAllowsAntialiasing(antialiasing)

        if t < phase1End {
            ctx.setFillColor(cream.cgColor)
            ctx.fill(frame)
            drawCells(ctx, t: t, scale: scale, ox: ox, oy: oy)
            drawCenterDisc(ctx, t: t, scale: scale, ox: ox, oy: oy)
        } else {
            ctx.setFillColor(navy.cgColor)
            ctx.fill(frame)
        }

        if t >= phase3Start {
            drawClusters(ctx, t: t, scale: scale, ox: ox, oy: oy)
        }

        guard includeEndWipe else { return }

        if t >= blackStart && t < blackEnd {
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
            ctx.fill(frame)
        } else if t >= blackEnd {
            drawAmberPanel(ctx, t: t, size: size, scale: scale, ox: ox, oy: oy)
        }
    }

    // MARK: - Part 1: dot grid + centre disc

    static func drawCells(_ ctx: CGContext, t: Double, scale: Double, ox: Double, oy: Double) {
        for row in -4...4 {
            for col in -7...7 {
                if col == 0 && row == 0 { continue }

                let dd = (Double(col * col + row * row)).squareRoot()
                let seed = easeOutCubic((t - (0.257 + 0.113 * dd)) / 0.15)
                if seed <= 0.01 { continue }

                let cx = ox + (refCX + Double(col) * pitch) * scale
                let cy = oy + (refCY + Double(row) * pitch) * scale
                let peak = peakBase + peakPerCell * dd
                let rise = riseValue((t - (peak - riseDuration)) / riseDuration)

                if ((col + row) & 1) != 0 {
                    // colour wave cell
                    var r = seedRadius + (coloredPeak - seedRadius) * rise
                    if t > peak {
                        let u = min(1.0, (t - peak) / 0.18)
                        r = coloredRest + (coloredPeak - coloredRest) * (1.0 - easeOutCubic(u))
                    }
                    // inward shrink, staggered from the outside
                    let shrinkStart = 2.74 - 0.040 * dd
                    let back = 0.5 - 0.5 * cos(Double.pi * clamp01((t - shrinkStart) / 0.31))
                    r = lerp(r, 0.0, back) * seed

                    if r > 9.0 {
                        fillCircle(ctx, cx, cy, r * scale, cellColors[cellColorIndex(col, row)])
                        continue
                    }
                    fillCircle(ctx, cx, cy, seedRadius * seed * scale, navy)
                } else {
                    // small navy dot that pulses as the wave passes
                    var r = seedRadius + (darkPeak - seedRadius) * rise
                    if t > peak {
                        let u = min(1.0, (t - peak) / 0.21)
                        r = seedRadius + (darkPeak - seedRadius) * (1.0 - easeOutCubic(u))
                    }
                    fillCircle(ctx, cx, cy, r * seed * scale, navy)
                }
            }
        }
    }

    static func cellColorIndex(_ col: Int, _ row: Int) -> Int {
        let q = Int(floor(Double(col - row + 3) / 2.0))
        return ((q % 4) + 4) % 4
    }

    static func drawCenterDisc(_ ctx: CGContext, t: Double, scale: Double, ox: Double, oy: Double) {
        // The reference already shows the full r=52 disc on its very first
        // frame, so there is no ease-in here.
        let pulse = 2.5 * sin(Double.pi * clamp01((t - 1.25) / 0.70))
        let r = centerRadius(t) + pulse
        fillCircle(ctx, ox + refCX * scale, oy + refCY * scale, r * scale, navy)
    }

    static func centerRadius(_ t: Double) -> Double {
        let grow = centerGrow
        if t <= grow[0].0 { return grow[0].1 }
        for i in 0 ..< (grow.count - 1) {
            let t0 = grow[i].0
            let r0 = grow[i].1
            let t1 = grow[i + 1].0
            let r1 = grow[i + 1].1
            if t >= t0 && t <= t1 {
                let u = (t - t0) / (t1 - t0)
                return exp(log(r0) + (log(r1) - log(r0)) * u)
            }
        }
        return grow[grow.count - 1].1
    }

    static func riseValue(_ z: Double) -> Double {
        if z <= 0.0 { return 0.0 }
        if z >= 1.0 { return 1.0 }
        let curve = riseCurve
        for i in 0 ..< (curve.count - 1) {
            let a = curve[i]
            let b = curve[i + 1]
            if z >= a.0 && z <= b.0 {
                return a.1 + (b.1 - a.1) * (z - a.0) / (b.0 - a.0)
            }
        }
        return 1.0
    }

    // MARK: - Part 2: concentric ring clusters

    static func drawClusters(_ ctx: CGContext, t: Double, scale: Double, ox: Double, oy: Double) {
        let tables = LaunchAnimationData.tables
        let ft = t * 30.0 + 1.0

        for (ci, cluster) in clusters.enumerated() {
            let cs = sample(tables.scale[ci], ft: ft,
                            start: LaunchAnimationData.ringFrameStart) / cluster.nominalOuter
            let cx = ox + cluster.cx * scale
            let cy = oy + cluster.cy * scale

            let pop = easeOutBack(clamp01((t - cluster.dotAppear) / 0.22))
            if pop > 0.02 {
                fillCircle(ctx, cx, cy, cluster.dotRadius * cs * pop * scale, cream)
            }

            for i in 0 ..< cluster.ringCount {
                let idx = cluster.firstRing + i
                let span = sample(tables.span[idx], ft: ft,
                                  start: LaunchAnimationData.ringFrameStart)
                let cover = sample(tables.cover[idx], ft: ft,
                                   start: LaunchAnimationData.ringFrameStart)
                if cover < 0.02 || span < 1.0 { continue }
                let gap = sample(tables.gap[idx], ft: ft,
                                 start: LaunchAnimationData.ringFrameStart)
                let radius = sample(tables.radius[idx], ft: ft,
                                    start: LaunchAnimationData.radiusFrameStart)
                let spec = LaunchAnimationData.rings[idx]
                drawArc(ctx, cx: cx, cy: cy,
                        radius: radius * scale,
                        lineWidth: spec.width * ringWidthScale * scale,
                        color: arcColors[spec.colorIndex],
                        span: span, gapCenter: gap)
            }
        }

        // three cream accent dots sharing one 120-degree symmetric orbit
        let phase = sample(tables.speckPhase, ft: ft,
                           start: LaunchAnimationData.speckFrameStart)
        let grow = clamp01((t - speckStart) / speckGrow)
        if grow > 0.0 {
            let r = speckRadius * grow * scale
            for k in 0 ..< 3 {
                let a = (phase + 120.0 * Double(k)) * Double.pi / 180.0
                let x = ox + (refCX + speckOrbit * cos(a)) * scale
                let y = oy + (refCY + speckOrbit * sin(a)) * scale
                fillCircle(ctx, x, y, r, cream)
            }
        }
    }

    static func drawArc(_ ctx: CGContext, cx: Double, cy: Double, radius: Double,
                        lineWidth: Double, color: RGB, span: Double, gapCenter: Double) {
        if span <= 0.5 { return }

        // The measured span already includes the two round caps, so the stroked
        // sweep has to be shortened by half a cap on each side.
        let capDegrees = lineWidth * 0.5 / max(radius, 1.0) * 180.0 / Double.pi
        let sweep = max(0.0, min(span, 360.0) - 2.0 * capDegrees)

        if sweep < 0.4 {
            let a = (gapCenter + 180.0) * Double.pi / 180.0
            fillCircle(ctx, cx + radius * cos(a), cy + radius * sin(a), lineWidth * 0.5, color)
            return
        }

        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(lineWidth)

        if span >= 359.5 {
            ctx.setLineCap(.butt)
            ctx.strokeEllipse(in: CGRect(x: cx - radius, y: cy - radius,
                                         width: radius * 2.0, height: radius * 2.0))
            return
        }

        ctx.setLineCap(.round)
        let start = (gapCenter + 180.0 - span * 0.5) * Double.pi / 180.0
        ctx.beginPath()
        ctx.addArc(center: CGPoint(x: cx, y: cy),
                   radius: radius,
                   startAngle: start,
                   endAngle: start + sweep * Double.pi / 180.0,
                   clockwise: false)
        ctx.strokePath()
    }

    // MARK: - Part 3: amber panel exit

    static func drawAmberPanel(_ ctx: CGContext, t: Double, size: CGSize, scale: Double,
                               ox: Double, oy: Double) {
        let x0 = wipeX(t)
        let topX = ox + x0 * scale - wipeSlope * oy
        let h = Double(size.height)
        let bottomX = topX + wipeSlope * h
        let right = Double(size.width) + 60.0

        ctx.setFillColor(amber.cgColor)
        ctx.beginPath()
        ctx.move(to: CGPoint(x: topX, y: 0))
        ctx.addLine(to: CGPoint(x: right, y: 0))
        ctx.addLine(to: CGPoint(x: right, y: h))
        ctx.addLine(to: CGPoint(x: bottomX, y: h))
        ctx.closePath()
        ctx.fillPath()
    }

    static func wipeX(_ t: Double) -> Double {
        let table = wipeOffset
        if t <= table[0].0 { return table[0].1 }
        for i in 0 ..< (table.count - 1) {
            let t0 = table[i].0
            let x0 = table[i].1
            let t1 = table[i + 1].0
            let x1 = table[i + 1].1
            if t >= t0 && t <= t1 {
                return x0 + (x1 - x0) * (t - t0) / (t1 - t0)
            }
        }
        return table[table.count - 1].1
    }

    // MARK: - Sampling helpers

    /// Piecewise linear sample of a per-source-frame table.
    static func sample(_ table: [Double], ft: Double, start: Double) -> Double {
        if table.isEmpty { return 0.0 }
        let i = ft - start
        if i <= 0.0 { return table[0] }
        if i >= Double(table.count - 1) { return table[table.count - 1] }
        let k = Int(floor(i))
        let u = i - Double(k)
        return table[k] + (table[k + 1] - table[k]) * u
    }

    // MARK: - Primitives

    static func fillCircle(_ ctx: CGContext, _ cx: Double, _ cy: Double, _ r: Double, _ color: RGB) {
        guard r > 0.1 else { return }
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2.0, height: r * 2.0))
    }

    static func clamp01(_ v: Double) -> Double { min(max(v, 0.0), 1.0) }

    static func lerp(_ a: Double, _ b: Double, _ u: Double) -> Double { a + (b - a) * u }

    static func easeOutCubic(_ t: Double) -> Double {
        let u = clamp01(t)
        return 1.0 - pow(1.0 - u, 3.0)
    }

    static func easeOutBack(_ t: Double) -> Double {
        let c1 = 1.9
        let c3 = c1 + 1.0
        let u = clamp01(t)
        let x = u - 1.0
        return 1.0 + c3 * x * x * x + c1 * x * x
    }
}

#if !HEADLESS_VIDEO_RENDER && canImport(SwiftUI)
#if canImport(UIKit)
/// CADisplayLink-driven clock, so the animation is locked to the panel refresh
/// rate instead of being re-timed by SwiftUI's own animation loop.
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

/// SwiftUI host for `LaunchAnimationRenderer`.
public struct LaunchAnimationView: View {
    public var includeEndWipe: Bool
    public var onComplete: (() -> Void)?

    #if canImport(UIKit)
    @StateObject private var clock: DisplayLinkClock

    public init(includeEndWipe: Bool = true, onComplete: (() -> Void)? = nil) {
        self.includeEndWipe = includeEndWipe
        self.onComplete = onComplete
        let dur = includeEndWipe ? LaunchAnimationRenderer.duration : 6.60
        _clock = StateObject(wrappedValue: DisplayLinkClock(duration: dur, onComplete: onComplete))
    }

    public var body: some View {
        Canvas { context, size in
            context.withCGContext { cg in
                LaunchAnimationRenderer.draw(in: cg, size: size, t: clock.elapsed,
                                             includeEndWipe: includeEndWipe)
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
        let dur = includeEndWipe ? LaunchAnimationRenderer.duration : 6.60
        TimelineView(.animation) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
            Canvas { context, size in
                context.withCGContext { cg in
                    LaunchAnimationRenderer.draw(in: cg, size: size,
                                                 t: min(elapsed, dur),
                                                 includeEndWipe: includeEndWipe)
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
