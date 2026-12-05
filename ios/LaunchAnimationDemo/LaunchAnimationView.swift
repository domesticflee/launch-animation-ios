import CoreGraphics
import Foundation
#if !HEADLESS_VIDEO_RENDER && canImport(SwiftUI)
import SwiftUI
#endif
#if !HEADLESS_VIDEO_RENDER && canImport(UIKit)
import UIKit
#endif
#if canImport(CoreText)
import CoreText
#endif

/// Frame-accurate re-creation of `Video Project 8.mp4` (1920x1080, 30 fps, 7.13 s),
/// with the ending restyled.
///
/// Every geometric quantity below was measured from the source frames (radial and
/// angular scans) rather than eyeballed, and the ring shape / radius / scale
/// tables are baked into `LaunchAnimationData`. The same renderer drives both the
/// iOS app and the headless 60 fps exporter used to verify parity.
///
/// Timeline
///   0.00 - 0.03  blank paper
///   0.03 - 3.43  white field, dot grid filling the whole screen, expanding navy disc
///   0.26 - 1.20  grid seeds pop in, radially from the centre
///   1.20 - 2.05  colour wave: dots swell to r=70 and settle at r=64
///   2.43 - 3.05  dots shrink back inwards
///   2.90 - 3.43  navy disc expands and swallows the frame
///   3.23 - 7.13  one concentric ring cluster, each ring drawn as a growing arc
///   7.13 - 8.13  outro: the finished logo lifts and shrinks into its lockup spot
///   7.88 - 8.93  outro: the wordmark rises in character by character, then a rule
///   8.93 - 9.60  hold on the finished lockup
///
/// Differences from the reference, all deliberate:
///   * The left and right clusters are dropped; only the centre one is drawn.
///   * The three orbiting accent dots are gone.
///   * The hard cut to black and the amber panel that sweeps it away are gone.
///   * The grid gains rows on screens taller than 16:9 so it fills a portrait
///     phone instead of sitting in a band across the middle of it.
///   * The four solid colours of the wave cells are replaced by flag emoji
///     badges (one flag per cell, cycling the ISO 3166-1 list).
///   * The post-transition ring logo is deliberately refreshed at 30 fps while
///     part 1 keeps the display's native rate.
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
    /// Part-1 paper background. Kept separate from `cream`, which is also the
    /// colour of the ring logo's inner arc on the navy field.
    public static let paperWhite = RGB(0xFFFFFF)
    public static let navy  = RGB(0x121933)
    public static let red   = RGB(0xE5462B)
    public static let amber = RGB(0xF3B43D)
    public static let teal  = RGB(0x1CA198)
    public static let blue  = RGB(0x2D58E8)

    /// 0 = cream, 1 = red, 2 = amber, 3 = teal, 4 = blue
    static let arcColors: [RGB] = [cream, red, amber, teal, blue]
    static let cellColors: [RGB] = [red, amber, teal, blue]

    public static let duration: Double = 9.6

    // MARK: - Outro (logo lockup + wordmark)

    /// The ring logo has finished drawing at 7.1333 s (source frame 214, the last
    /// entry in the baked tables). From there the finished mark lifts towards the
    /// upper part of the screen while shrinking, settling into a lockup with the
    /// wordmark underneath it.
    static let outroStart = 7.1333
    /// The lift is eased at both ends so the logo leaves and arrives at rest.
    static let outroMoveDuration = 1.0
    /// The wordmark starts while the logo is still settling, so the two read as
    /// one gesture rather than two queued ones.
    static let outroTextDelay = 0.75
    static let outroCharStagger = 0.06
    static let outroCharDuration = 0.45
    static let outroRuleDelay = 0.45
    static let outroRuleDuration = 0.60

    // MARK: - Post-transition frame rate
    /// After the navy disc has covered the screen, the ring logo is deliberately
    /// refreshed at 30 fps instead of the display/export rate. The video container
    /// stays at its native frame rate; only the sampled time is quantised, so
    /// consecutive 60 fps frames render identically during part 2.
    public static let transitionFrameRate: Double = 30.0

    /// Quantise `t` to a 30 fps grid only for the post-transition segment.
    /// Part 1 keeps continuous time (full smoothness on 60/120 Hz displays).
    public static func effectiveTime(_ t: Double) -> Double {
        guard t >= phase3Start else { return t }
        let step = 1.0 / transitionFrameRate
        return phase3Start + floor((t - phase3Start) / step) * step
    }

    // MARK: - Reference geometry (all constants below are in 1920x1080 units)

    static let refW: Double = 1920.0
    static let refH: Double = 1080.0
    static let refCX: Double = 959.5
    static let refCY: Double = 539.5
    static let pitch: Double = 150.0

    /// The reference grid is 15 x 9 with clear margins of 190 px left/right and
    /// 100 px top/bottom. Screens taller or wider than 16:9 keep those margins
    /// and add rows or columns, so the field fills the screen instead of
    /// sitting in a band across the middle of it.
    static let refHalfCols = 7
    static let refHalfRows = 4
    /// Farthest cell from the centre in the reference grid, sqrt(7^2 + 4^2).
    /// The wave timing is keyed to distance in cells, so it is rescaled by this
    /// over the actual farthest cell: an extended grid then runs on exactly the
    /// reference timeline instead of pushing its outer dots past the disc.
    static let refMaxDD = 8.062257495

    // MARK: - Timeline boundaries

    static let phase3Start = 3.2333
    static let phase1End = 3.4333

    // MARK: - Part 1 constants

    /// Seed radius of every grid dot before the wave reaches it.
    static let seedRadius = 6.9
    static let coloredPeak = 70.0
    static let coloredRest = 64.0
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
        let dotRadius: Double
        let dotAppear: Double
        let nominalOuter: Double
        let firstRing: Int
        let ringCount: Int
    }

    /// Only the centre cluster survives. The reference also has a four-ring
    /// cluster on the left and a three-ring one on the right; the logo is a
    /// single mark now, so they are not drawn and not tabulated here.
    static let cluster = Cluster(dotRadius: 22.0, dotAppear: 3.30,
                                 nominalOuter: 416.0, firstRing: 0, ringCount: 7)

    /// Outer diameter of the finished logo in reference units: the outermost
    /// ring settles at r = 415.4 with a 25-unit stroke, so its outer edge sits
    /// at 427.9.
    static let logoDiameter = 856.0

    /// Fraction of the shorter screen edge the logo spans. Sizing against the
    /// 1920x1080 reference frame instead would leave it at 43 % of a portrait
    /// screen's width, stranded between two large empty bands.
    static let logoFill = 0.80

    // MARK: - Entry point

    public static func draw(in ctx: CGContext, size: CGSize, t rawT: Double) {
        // Part 2 is intentionally refreshed at 30 fps. Quantising here covers
        // both the iOS app and the headless exporter with one change.
        let t = effectiveTime(rawT)
        let w = Double(size.width)
        let h = Double(size.height)
        let scale = min(w / refW, h / refH)
        let ox = w * 0.5 - refW * 0.5 * scale
        let oy = h * 0.5 - refH * 0.5 * scale
        let frame = CGRect(x: 0, y: 0, width: size.width, height: size.height)

        ctx.setShouldAntialias(antialiasing)
        ctx.setAllowsAntialiasing(antialiasing)

        if t < phase1End {
            ctx.setFillColor(paperWhite.cgColor)
            ctx.fill(frame)
            drawCells(ctx, t: t, scale: scale, ox: ox, oy: oy, size: size)
            drawCenterDisc(ctx, t: t, scale: scale, ox: ox, oy: oy, size: size)
        } else {
            ctx.setFillColor(navy.cgColor)
            ctx.fill(frame)
        }

        if t >= phase3Start {
            drawCluster(ctx, t: t, size: size)
        }
    }

    // MARK: - Flag emoji (part 1 colour cells)

    /// Full ISO 3166-1 alpha-2 list (249 codes) from Foundation. `Locale.isoRegionCodes`
    /// is stable across iOS/macOS, so every cell gets a deterministic flag and the
    /// whole set cycles before any repeats.
    static let flagCodes: [String] = Locale.isoRegionCodes.filter { $0.count == 2 }.sorted()

    /// Unicode Regional Indicator Symbol Letter A. An ISO code is converted to
    /// two of these scalars, which the system emoji font renders as one flag.
    static let regionalIndicatorBase: UInt32 = 0x1F1E6

    static func flagEmoji(for code: String) -> String? {
        let upper = code.uppercased()
        guard upper.count == 2 else { return nil }
        var scalars = String.UnicodeScalarView()
        for c in upper.unicodeScalars {
            guard c.value >= 65, c.value <= 90 else { return nil }
            guard let s = UnicodeScalar(regionalIndicatorBase + (c.value - 65)) else { return nil }
            scalars.append(s)
        }
        return String(scalars)
    }

    /// Draw a flag emoji clipped to the dot's circle. CoreText renders colour
    /// emoji into the current CGContext on both UIKit and the headless macOS
    /// exporter; `NSString.draw` would need a UI/AppKit graphics context and
    /// cannot be used from the AVAssetWriter pixel-buffer path.
    static func drawFlag(_ ctx: CGContext, code: String, cx: Double, cy: Double, radius: Double) {
        guard radius > 1.0, let emoji = flagEmoji(for: code) else { return }
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: cx - radius, y: cy - radius,
                                  width: radius * 2.0, height: radius * 2.0))
        ctx.clip()
        // Both callers hand us a y-down context (SwiftUI Canvas and the flipped
        // AVAssetWriter buffer). CoreText lives in y-up text space, so flip here.
        ctx.translateBy(x: CGFloat(cx), y: CGFloat(cy))
        ctx.scaleBy(x: 1.0, y: -1.0)

        let fontSize = CGFloat(radius) * 1.55
        // CTFontCreateWithName returns a NON-optional CTFont. Piping it through
        // `??` makes the attribute value an Optional, which CoreText silently
        // ignores -> the emoji glyphs never render. Keep it non-optional.
        let font: CTFont = CTFontCreateWithName("AppleColorEmoji" as CFString, fontSize, nil)
        let attrs: [CFString: Any] = [kCTFontAttributeName: font]
        if let attrStr = CFAttributedStringCreate(nil, emoji as CFString, attrs as CFDictionary) {
            let line = CTLineCreateWithAttributedString(attrStr)
            // CTLineGetImageBounds returns a zero-size rect for colour emoji in
            // the headless AVAssetWriter context (verified: width=height=0), so
            // do NOT use it to decide whether to draw or to centre. A flag glyph
            // is ~1.3em wide and ~1em tall; centre that box on the circle.
            let glyphW = fontSize * 1.30
            let glyphH = fontSize
            ctx.textPosition = CGPoint(x: -glyphW * 0.5,
                                       y: -glyphH * 0.28)
            CTLineDraw(line, ctx)
        }
        ctx.restoreGState()
    }

    /// Deterministic flag per grid cell: cycles the whole ISO list before any
    /// repeat, so a field of dots shows many different flags.
    static func flagCode(col: Int, row: Int) -> String {
        guard !flagCodes.isEmpty else { return "US" }
        let h = abs(col * 131 + row * 617 + 7919)
        return flagCodes[h % flagCodes.count]
    }

    // MARK: - Part 1: dot grid + centre disc

    static func drawCells(_ ctx: CGContext, t: Double, scale: Double, ox: Double, oy: Double,
                          size: CGSize) {
        // Fit the grid to the actual screen so the outermost cells sit just
        // past the edge (half a dot bleeding off). Deriving from the viewport
        // instead of a fixed 15x9 keeps the field full on any aspect ratio,
        // and leaves `gap = pitch - 2*r` as breathing room between flags.
        let dotR = coloredRest * scale
        let stepPx = pitch * scale
        let halfCols = max(3, Int(floor((Double(size.width) * 0.5 - dotR * 0.5) / stepPx)))
        let halfRows = max(3, Int(floor((Double(size.height) * 0.5 - dotR * 0.5) / stepPx)))

        // Wave timing is keyed to distance in cells, and the reference only
        // ever reaches sqrt(7^2+4^2). Rescaling keeps an extended grid on the
        // reference timeline: the outermost dots still peak and shrink when
        // the reference's outermost dots do, instead of being swallowed by the
        // navy disc before they have finished swelling.
        let far = (Double(halfCols * halfCols + halfRows * halfRows)).squareRoot()
        let ddScale = refMaxDD / far

        for row in -halfRows ... halfRows {
            for col in -halfCols ... halfCols {
                if col == 0 && row == 0 { continue }

                let dd = (Double(col * col + row * row)).squareRoot() * ddScale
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
                        // Colour cell -> flag emoji badge, clipped to the same
                        // circle the solid dot used to fill.
                        drawFlag(ctx, code: flagCode(col: col, row: row),
                                 cx: cx, cy: cy, radius: r * scale)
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

    static func drawCenterDisc(_ ctx: CGContext, t: Double, scale: Double, ox: Double, oy: Double,
                               size: CGSize) {
        // The reference already shows the full r=52 disc on its very first
        // frame, so there is no ease-in here.
        let pulse = 2.5 * sin(Double.pi * clamp01((t - 1.25) / 0.70))

        // The measured growth tops out at r=1200, which clears the corners of
        // the 1920x1080 frame (half-diagonal 1101). A taller screen needs more
        // than that at the same scale, so the growth is remapped onto whatever
        // radius actually reaches the corners. The resting radius and the
        // growth *shape* are untouched, and 16:9 is bit-identical.
        let halfDiag = 0.5 * (Double(size.width) * Double(size.width)
                              + Double(size.height) * Double(size.height)).squareRoot()
        let rest = centerGrow[0].1
        let tableEnd = centerGrow[centerGrow.count - 1].1
        let needed = max(tableEnd, halfDiag / scale)
        let progress = (centerRadius(t) - rest) / (tableEnd - rest)
        let r = rest + progress * (needed - rest) + pulse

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

    // MARK: - Part 2: the ring logo

    static func drawCluster(_ ctx: CGContext, t: Double, size: CGSize) {
        let tables = LaunchAnimationData.tables
        let ft = t * 30.0 + 1.0
        let w = Double(size.width)
        let h = Double(size.height)
        // The logo is sized against the shorter screen edge rather than the
        // 1920x1080 reference frame, so it fills a portrait screen instead of
        // shrinking into a strip across the middle of it.
        let baseScale = logoFill * min(w, h) / logoDiameter

        // Outro: the finished mark lifts and shrinks into its lockup position.
        // Position and scale share one eased parameter, so the mark travels in a
        // straight line instead of arcing.
        let lift = easeInOutCubic((t - outroStart) / outroMoveDuration)
        let layout = outroLayout(size: size)
        let scale = lerp(baseScale, layout.ringScale, lift)
        let cx = w * 0.5
        let cy = lerp(h * 0.5, layout.ringCY, lift)

        let cs = sample(tables.scale[0], ft: ft,
                        start: LaunchAnimationData.ringFrameStart) / cluster.nominalOuter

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
                    lineWidth: spec.width * scale,
                    color: arcColors[spec.colorIndex],
                    span: span, gapCenter: gap)
        }

        drawWordmark(ctx, t: t, size: size, layout: layout)
    }

    // MARK: - Outro layout

    /// Where the logo and the wordmark end up. Everything is a fraction of the
    /// shorter screen edge, so the lockup keeps its proportions on a portrait
    /// phone and on a 16:9 export alike, and the whole group is centred with a
    /// slight upward bias (optical centre) rather than dead centre.
    struct OutroLayout {
        let ringCY: Double
        let ringScale: Double
        let textCY: Double
        let fontSize: Double
        let ruleY: Double
        let ruleWidth: Double
        let ruleThickness: Double
    }

    static func outroLayout(size: CGSize) -> OutroLayout {
        let w = Double(size.width)
        let h = Double(size.height)
        let m = min(w, h)
        let diameter = 0.46 * m
        let gap = 0.075 * m
        let fontSize = 0.088 * m
        let lineHeight = fontSize * 1.18
        let lockup = diameter + gap + lineHeight
        let top = (h - lockup) * 0.5 - 0.012 * h
        return OutroLayout(ringCY: top + diameter * 0.5,
                           ringScale: diameter / logoDiameter,
                           textCY: top + diameter + gap + lineHeight * 0.5,
                           fontSize: fontSize,
                           ruleY: top + diameter + gap + lineHeight * 0.5
                                  + 0.45 * fontSize + 0.05 * m,
                           ruleWidth: 0.22 * m,
                           ruleThickness: max(2.0, 0.0025 * m))
    }

    // MARK: - Wordmark

    /// PingFang SC is the system Chinese face on both iOS and macOS, so the
    /// wordmark is identical in the app and in the headless export.
    /// `CTFontCreateForString` cascades to a face that can actually draw the CJK
    /// probe string if the named face is unavailable, so the text never degrades
    /// into tofu boxes.
    static func wordmarkFont(size: Double, semibold: Bool) -> CTFont {
        let name = semibold ? "PingFangSC-Semibold" : "PingFangSC-Medium"
        let base = CTFontCreateWithName(name as CFString, CGFloat(size), nil)
        let probe = "探针" as CFString
        return CTFontCreateForString(base, probe, CFRangeMake(0, CFStringGetLength(probe)))
    }

    /// "探针" set heavy in cream, "Beta1.0" lighter in amber, so the product name
    /// and the version read as two weights of one line. Each character rises into
    /// place and fades in on its own stagger; a hairline rule then draws outward
    /// from the centre to close the lockup.
    static func drawWordmark(_ ctx: CGContext, t: Double, size: CGSize, layout: OutroLayout) {
        let start = outroStart + outroTextDelay
        guard t > start else { return }
        let cx = Double(size.width) * 0.5
        let fs = layout.fontSize

        struct Glyph {
            let line: CTLine
            let color: RGB
            let width: Double
            let tracking: Double
        }

        let segments: [(String, Bool, RGB, Double)] = [
            ("探针", true, cream, 0.06),
            ("Beta1.0", false, amber, 0.02),
        ]

        var glyphs: [Glyph] = []
        var total = 0.0
        for (text, semibold, color, tracking) in segments {
            let font = wordmarkFont(size: fs, semibold: semibold)
            for ch in text {
                // CoreText paints glyphs black when the run carries no explicit
                // foreground colour, so the palette colour has to go on the
                // attributed string; the fade-in stays on the context alpha.
                let attrs: [CFString: Any] = [
                    kCTFontAttributeName: font,
                    kCTForegroundColorAttributeName: color.cgColor,
                ]
                guard let attr = CFAttributedStringCreate(nil, String(ch) as CFString,
                                                          attrs as CFDictionary) else { continue }
                let line = CTLineCreateWithAttributedString(attr)
                let width = Double(CTLineGetTypographicBounds(line, nil, nil, nil))
                glyphs.append(Glyph(line: line, color: color, width: width, tracking: tracking))
                total += width + tracking * fs
            }
        }
        // Drop the trailing tracking so the line is optically centred.
        if let last = glyphs.last { total -= last.tracking * fs }

        // Centre the line on the real glyph outlines rather than on font
        // metrics: PingFang's ascent/descent include a lot of leading, and
        // centring on those leaves the text visibly high. Glyph-path bounds are
        // reliable for ordinary text (they only came back empty for colour
        // emoji), with the em-box estimate as a fallback.
        var minY = Double.greatestFiniteMagnitude
        var maxY = -Double.greatestFiniteMagnitude
        for g in glyphs {
            let b = CTLineGetBoundsWithOptions(g.line, .useGlyphPathBounds)
            guard b.height > 0 else { continue }
            minY = min(minY, Double(b.minY))
            maxY = max(maxY, Double(b.maxY))
        }
        let glyphMid = minY <= maxY ? (minY + maxY) * 0.5 : 0.37 * fs

        // Both callers hand us a y-down context, so flip into text space around
        // the line's centre.
        var x = -total * 0.5
        for (i, g) in glyphs.enumerated() {
            let p = clamp01((t - (start + Double(i) * outroCharStagger)) / outroCharDuration)
            let e = easeOutCubic(p)
            if e > 0.01 {
                ctx.saveGState()
                ctx.translateBy(x: CGFloat(cx), y: CGFloat(layout.textCY))
                ctx.scaleBy(x: 1.0, y: -1.0)
                ctx.setAlpha(CGFloat(e))
                ctx.setFillColor(g.color.cgColor)
                // Characters rise into place from below, in text space (y up).
                ctx.textPosition = CGPoint(x: CGFloat(x),
                                           y: CGFloat(-glyphMid - (1.0 - e) * 0.30 * fs))
                CTLineDraw(g.line, ctx)
                ctx.restoreGState()
            }
            x += g.width + g.tracking * fs
        }

        let rp = clamp01((t - (start + outroRuleDelay)) / outroRuleDuration)
        if rp > 0.01 {
            let half = layout.ruleWidth * 0.5 * easeOutCubic(rp)
            ctx.saveGState()
            ctx.setAlpha(CGFloat(0.35 * min(1.0, rp * 3.0)))
            ctx.setStrokeColor(cream.cgColor)
            ctx.setLineWidth(CGFloat(layout.ruleThickness))
            ctx.setLineCap(.round)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx - half, y: layout.ruleY))
            ctx.addLine(to: CGPoint(x: cx + half, y: layout.ruleY))
            ctx.strokePath()
            ctx.restoreGState()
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

    static func easeInOutCubic(_ t: Double) -> Double {
        let u = clamp01(t)
        if u < 0.5 { return 4.0 * u * u * u }
        let v = -2.0 * u + 2.0
        return 1.0 - pow(v, 3.0) / 2.0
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
    public var onComplete: (() -> Void)?

    #if canImport(UIKit)
    @StateObject private var clock: DisplayLinkClock

    public init(onComplete: (() -> Void)? = nil) {
        self.onComplete = onComplete
        _clock = StateObject(wrappedValue: DisplayLinkClock(duration: LaunchAnimationRenderer.duration,
                                                            onComplete: onComplete))
    }

    public var body: some View {
        Canvas { context, size in
            context.withCGContext { cg in
                LaunchAnimationRenderer.draw(in: cg, size: size, t: clock.elapsed)
            }
        }
        .ignoresSafeArea()
        .onAppear { clock.start() }
        .onDisappear { clock.stop() }
    }
    #else
    @State private var startDate = Date()
    @State private var didNotify = false

    public init(onComplete: (() -> Void)? = nil) {
        self.onComplete = onComplete
    }

    public var body: some View {
        let dur = LaunchAnimationRenderer.duration
        TimelineView(.animation) { timeline in
            let elapsed = max(0, timeline.date.timeIntervalSince(startDate))
            Canvas { context, size in
                context.withCGContext { cg in
                    LaunchAnimationRenderer.draw(in: cg, size: size, t: min(elapsed, dur))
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
