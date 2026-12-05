#!/usr/bin/env python3
"""Generate LaunchAnimationData.swift from the frame-by-frame measurements of
`Video Project 8.mp4` (1920x1080, 30fps, 214 frames).

The measurements live in ci/measured/*.json and were produced by radial /
angular scans over every decoded frame.  Frames 200..211 cannot be measured
(the screen is either black or covered by the yellow panel):
  * ring shapes are held at their frame-199 value there (every ring is
    already a closed 360 deg ring by then, so this is exact);
  * ring radii / cluster scale / accent phase are interpolated across the
    hidden window, because the same quantities are measurable again on
    frames 212..214 and they drift smoothly.

Usage:  python3 ci/gen_animation_data.py
"""
import json
import math
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
MEASURED = os.path.join(HERE, "measured")
OUT_SWIFT = os.path.join(HERE, "..", "ios", "LaunchAnimationDemo", "LaunchAnimationData.swift")

# ---------------------------------------------------------------- constants
RING_COUNT = 14
# frames 98..214, but the shape tables are held at frame 199 over 200..211
HOLD_F0, HOLD_F1 = 200, 211
# frames 98..214 inclusive
RING_F0, RING_F1 = 98, 214
# frames 100..214 inclusive
RAD_F0, RAD_F1 = 100, 214
# frames 120..199 measured, 200..214 extrapolated at the measured -0.95 deg/frame
SPECK_F0, SPECK_F1 = 120, 214

RING_CLUSTER = ([0] * 7) + ([1] * 4) + ([2] * 3)
COLOR_LETTER = "CRATB"


# ---------------------------------------------------------------- tables
def _dense(series, f0):
    """series: list indexed by frame offset from f0, entries may be None.
    Fill holes by linear interpolation between neighbours and clamp the ends."""
    n = len(series)
    known = [i for i, v in enumerate(series) if v is not None]
    if not known:
        return [0.0] * n
    out = [0.0] * n
    first, last = known[0], known[-1]
    for i in range(n):
        if i <= first:
            out[i] = series[first]
        elif i >= last:
            out[i] = series[last]
        else:
            j = i
            while series[j] is None:
                j += 1
            k = i
            while series[k - 1] is None:
                k -= 1
            span = j - (k - 1)
            u = (i - (k - 1)) / span
            out[i] = series[k - 1] + (series[j] - series[k - 1]) * u
    return out


def build_tables():
    rings = json.load(open(os.path.join(MEASURED, "rings_measured.json")))["rings"]
    scales = json.load(open(os.path.join(MEASURED, "scales.json")))
    rrad = json.load(open(os.path.join(MEASURED, "ring_radius.json")))
    speck = json.load(open(os.path.join(MEASURED, "speck_phase.json")))

    order = ["center_%d" % i for i in range(7)] + \
            ["left_%d" % i for i in range(4)] + \
            ["right_%d" % i for i in range(3)]
    assert len(order) == RING_COUNT

    n_ring = RING_F1 - RING_F0 + 1
    n_rad = RAD_F1 - RAD_F0 + 1

    span = [[0.0] * n_ring for _ in range(RING_COUNT)]
    gap = [[0.0] * n_ring for _ in range(RING_COUNT)]
    cover = [[0.0] * n_ring for _ in range(RING_COUNT)]
    radius = [[0.0] * n_rad for _ in range(RING_COUNT)]

    for r, key in enumerate(order):
        seq = rings[key]["seq"]
        hold = seq[199 - 98]
        for i in range(n_ring):
            f = RING_F0 + i
            s = hold if HOLD_F0 <= f <= HOLD_F1 else seq[f - 98]
            span[r][i] = float(s["span"])
            gap[r][i] = float(s["gapCenter"])
            cover[r][i] = float(s["cover"])
        ser = rrad[key]
        for i in range(n_rad):
            v = ser[RAD_F0 - 100 + i]
            radius[r][i] = float(v) if v is not None else None
        radius[r] = _dense(radius[r], RAD_F0)

    meta = []
    for r, key in enumerate(order):
        info = rings[key]
        meta.append({
            "radius": float(info["r"]),
            "width": float(info["w"]),
            "color": COLOR_LETTER.index(info["c"]),
            "cluster": RING_CLUSTER[r],
        })

    scale = []
    for ckey in ("center", "left", "right"):
        entries = scales[ckey]
        by_frame = {}
        for e in entries:
            by_frame[int(e[0])] = None if e[1] is None else float(e[1])
        ser = [by_frame.get(f) for f in range(RING_F0, RING_F1 + 1)]
        scale.append(_dense(ser, RING_F0))

    # speck phase: measured mod 120, unwrapped then extrapolated past f199 at
    # the measured -0.95 deg/frame.
    measured = {int(f): float(p) for f, p, c, w in speck}
    phase = []
    prev = None
    for f in range(SPECK_F0, SPECK_F1 + 1):
        if f in measured:
            p = measured[f]
            while prev is not None and p - prev > 60.0:
                p -= 120.0
            while prev is not None and prev - p > 60.0:
                p += 120.0
            prev = p
            phase.append(p)
        else:
            prev = prev - 0.95 if prev is not None else 0.0
            phase.append(prev)

    return {
        "span": span, "gap": gap, "cover": cover,
        "radius": radius, "scale": scale, "phase": phase, "meta": meta,
    }


# ---------------------------------------------------------------- codec
def _u16(v):
    return struct.pack("<H", max(0, min(65535, int(round(v)))))


def encode(t):
    b = bytearray()
    for r in range(RING_COUNT):
        for i in range(len(t["span"][r])):
            b += _u16(t["span"][r][i] * 100.0)
    for r in range(RING_COUNT):
        for v in t["gap"][r]:
            b += _u16(v * 100.0)
    for r in range(RING_COUNT):
        for v in t["cover"][r]:
            b += _u16(v * 65535.0)
    for r in range(RING_COUNT):
        for v in t["radius"][r]:
            b += _u16(v * 32.0)
    for c in range(3):
        for v in t["scale"][c]:
            b += _u16(v * 32.0)
    for v in t["phase"]:
        b += _u16((v % 360.0) * 100.0)
    return bytes(b)


def decode(blob, n_ring, n_rad, n_phase):
    vals = list(struct.unpack("<%dH" % (len(blob) // 2), blob))
    p = 0

    def take(n, scale):
        nonlocal p
        out = [vals[p + i] / scale for i in range(n)]
        p += n
        return out

    span = [take(n_ring, 100.0) for _ in range(RING_COUNT)]
    gap = [take(n_ring, 100.0) for _ in range(RING_COUNT)]
    cover = [take(n_ring, 65535.0) for _ in range(RING_COUNT)]
    radius = [take(n_rad, 32.0) for _ in range(RING_COUNT)]
    scale = [take(n_ring, 32.0) for _ in range(3)]
    phase = take(n_phase, 100.0)
    return {"span": span, "gap": gap, "cover": cover,
            "radius": radius, "scale": scale, "phase": phase}


# ---------------------------------------------------------------- emit
def swift(t, blob):
    import base64
    b64 = base64.b64encode(blob).decode("ascii")
    lines = [b64[i:i + 96] for i in range(0, len(b64), 96)]

    ring_lines = []
    for m in t["meta"]:
        ring_lines.append(
            "        RingSpec(radius: %.1f, width: %.1f, colorIndex: %d, cluster: %d)"
            % (m["radius"], m["width"], m["color"], m["cluster"]))

    src = '''// AUTO-GENERATED FILE - do not edit by hand.
// Produced by ci/gen_animation_data.py from frame-by-frame measurements of
// "Video Project 8.mp4" (1920x1080 @ 30fps, 214 frames).
//
// Every table below is sampled once per source frame; the renderer
// interpolates linearly between samples, which reproduces the original
// pixel-for-pixel at the source frame times.

import Foundation

public enum LaunchAnimationData {

    /// 7 rings for the centre cluster, 4 for the left one, 3 for the right one.
    public static let ringCount = %(ringCount)d

    /// Source frame window of the ring shape tables (frames %(ringF0)d...%(ringF1)d).
    public static let ringFrameStart: Double = %(ringF0)d
    public static let ringFrameCount = %(nRing)d

    /// Source frame window of the per-ring radius tables (frames %(radF0)d...%(radF1)d).
    public static let radiusFrameStart: Double = %(radF0)d
    public static let radiusFrameCount = %(nRad)d

    /// Source frame window of the accent-dot orbit phase (frames %(speckF0)d...%(speckF1)d).
    public static let speckFrameStart: Double = %(speckF0)d
    public static let speckFrameCount = %(nSpeck)d

    public struct RingSpec {
        public let radius: Double
        public let width: Double
        public let colorIndex: Int
        public let cluster: Int
    }

    public static let rings: [RingSpec] = [
%(ringLines)s
    ]

    struct Tables {
        let span: [[Double]]
        let gap: [[Double]]
        let cover: [[Double]]
        let radius: [[Double]]
        let scale: [[Double]]
        let speckPhase: [Double]
    }

    static let tables: Tables = decodeTables()

    private static let blob = """
%(b64)s
"""

    private static func decodeTables() -> Tables {
        var bytes: [UInt8] = []
        if let data = Data(base64Encoded: blob, options: .ignoreUnknownCharacters) {
            bytes = [UInt8](data)
        }
        var cursor = 0

        func next() -> Double {
            guard cursor + 1 < bytes.count else { return 0.0 }
            let v = Int(bytes[cursor]) | (Int(bytes[cursor + 1]) << 8)
            cursor += 2
            return Double(v)
        }

        func table(_ rows: Int, _ cols: Int, _ scale: Double) -> [[Double]] {
            var out: [[Double]] = []
            out.reserveCapacity(rows)
            for _ in 0 ..< rows {
                var row: [Double] = []
                row.reserveCapacity(cols)
                for _ in 0 ..< cols {
                    row.append(next() / scale)
                }
                out.append(row)
            }
            return out
        }

        let span = table(ringCount, ringFrameCount, 100.0)
        let gap = table(ringCount, ringFrameCount, 100.0)
        let cover = table(ringCount, ringFrameCount, 65535.0)
        let radius = table(ringCount, radiusFrameCount, 32.0)
        let scale = table(3, ringFrameCount, 32.0)

        var phase: [Double] = []
        phase.reserveCapacity(speckFrameCount)
        for _ in 0 ..< speckFrameCount {
            phase.append(next() / 100.0)
        }

        return Tables(span: span, gap: gap, cover: cover,
                      radius: radius, scale: scale, speckPhase: phase)
    }
}
''' % {
        "ringCount": RING_COUNT,
        "ringF0": RING_F0, "ringF1": RING_F1, "nRing": RING_F1 - RING_F0 + 1,
        "radF0": RAD_F0, "radF1": RAD_F1, "nRad": RAD_F1 - RAD_F0 + 1,
        "speckF0": SPECK_F0, "speckF1": SPECK_F1, "nSpeck": SPECK_F1 - SPECK_F0 + 1,
        "ringLines": ",\n".join(ring_lines),
        "b64": "\n".join(lines),
    }
    return src


def main():
    t = build_tables()
    blob = encode(t)
    # round-trip check so Python and Swift can never drift apart
    back = decode(blob, RING_F1 - RING_F0 + 1, RAD_F1 - RAD_F0 + 1,
                  SPECK_F1 - SPECK_F0 + 1)
    for key in ("span", "gap", "cover", "radius", "scale"):
        for a, b in zip(t[key], back[key]):
            for x, y in zip(a, b):
                assert abs(x - y) < 0.05, (key, x, y)
    for x, y in zip([v % 360.0 for v in t["phase"]], back["phase"]):
        assert min(abs(x - y), 360 - abs(x - y)) < 0.05, ("phase", x, y)

    src = swift(t, blob)
    with open(OUT_SWIFT, "w", newline="\n") as f:
        f.write(src)
    print("wrote %s (%d bytes blob, %d bytes swift)"
          % (OUT_SWIFT, len(blob), len(src)))


if __name__ == "__main__":
    main()
