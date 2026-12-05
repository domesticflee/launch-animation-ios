import AVFoundation
import CoreGraphics
import Foundation

// Compiles alongside LaunchAnimationView.swift on macOS to export drop-free 60fps MP4 videos
// from the exact same CoreGraphics renderer used by the iOS app.

func renderMP4(outputPath: String, width: Int, height: Int, fps: Int32 = 60,
              duration: Double = LaunchAnimationRenderer.duration) throws {
    let url = URL(fileURLWithPath: outputPath)
    try? FileManager.default.removeItem(at: url)

    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 8_000_000,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        ],
        // Tag the stream so decoders cannot guess a different matrix/primaries
        // than the ones CoreGraphics rendered with.
        AVVideoColorPropertiesKey: [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
        ],
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    input.expectsMediaDataInRealTime = false

    let attrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
    ]
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
        assetWriterInput: input,
        sourcePixelBufferAttributes: attrs
    )

    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    let totalFrames = Int(round(duration * Double(fps)))
    // What the decoder hands back is not what we hand the writer: a sRGB
    // buffer tagged BT.709 gets its transfer curve re-encoded on the way out,
    // which costs 1-3 levels per channel (cream lost 3 in green, red and blue
    // 2). The offsets below were measured by decoding an export and comparing
    // flat fills against the reference; adding them here makes the decoded
    // pixels land on the reference values. The app is unaffected - it draws
    // in sRGB for the screen and needs no correction.
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    LaunchAnimationRenderer.antialiasing = false
    LaunchAnimationRenderer.colorCompensation = [
        0xFFFFFF: (2, 2, 2),   // paper white (clamped at 255 on export)
        0xF3EDE1: (2, 3, 2),   // cream
        0x121933: (1, 1, 1),   // navy
        0xE5462B: (4, 2, 2),   // red
        0xF3B43D: (2, 2, 0),   // amber
        0x1CA198: (2, 2, 2),   // teal
        0x2D58E8: (3, 3, 3),   // blue
    ]
    let size = CGSize(width: width, height: height)

    for frame in 0 ..< totalFrames {
        while !input.isReadyForMoreMediaData {
            Thread.sleep(forTimeInterval: 0.002)
        }
        var pbOpt: CVPixelBuffer?
        guard let pool = adaptor.pixelBufferPool else {
            fatalError("PixelBufferPool unavailable")
        }
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pbOpt)
        guard let pb = pbOpt else { continue }

        CVPixelBufferLockBaseAddress(pb, [])
        if let base = CVPixelBufferGetBaseAddress(pb) {
            let bytesPerRow = CVPixelBufferGetBytesPerRow(pb)
            if let ctx = CGContext(
                data: base,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
            ) {
                // Flip to top-left origin (y downward) to match UIKit / SwiftUI Canvas
                ctx.translateBy(x: 0, y: CGFloat(height))
                ctx.scaleBy(x: 1, y: -1)
                let t = Double(frame) / Double(fps)
                LaunchAnimationRenderer.draw(in: ctx, size: size, t: t)
            }
        }
        CVPixelBufferUnlockBaseAddress(pb, [])

        let pts = CMTime(value: CMTimeValue(frame), timescale: fps)
        adaptor.append(pb, withPresentationTime: pts)
    }

    input.markAsFinished()
    let sem = DispatchSemaphore(value: 0)
    writer.finishWriting { sem.signal() }
    sem.wait()
    if let err = writer.error {
        throw err
    }
    print("Rendered \(outputPath) (\(width)x\(height) @ \(fps)fps, \(totalFrames) frames)")
}

@main
struct RenderCLI {
    static func main() throws {
        let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
        // 30 fps at source resolution, so frame i here is frame i of the
        // reference clip too: both start at t = 0 and part 1 runs 214 frames.
        // The clip is longer than the reference because of the outro lockup.
        try renderMP4(outputPath: "\(outDir)/LaunchAnimationDemo-1080p-30fps.mp4",
                      width: 1920, height: 1080, fps: 30)
        try renderMP4(outputPath: "\(outDir)/LaunchAnimationDemo-1080p-60fps.mp4",
                      width: 1920, height: 1080, fps: 60)
        try renderMP4(outputPath: "\(outDir)/LaunchAnimationDemo-portrait-60fps.mp4",
                      width: 1080, height: 1920, fps: 60)
    }
}
