import AVFoundation
import CoreGraphics
import Foundation

// Compiles alongside LaunchAnimationView.swift on macOS to export drop-free 60fps MP4 videos
// from the exact same CoreGraphics renderer used by the iOS app.

func renderMP4(outputPath: String, width: Int, height: Int, fps: Int32 = 60, duration: Double = 7.1333) throws {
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
    // Draw straight into the space the writer is tagged with. Handing it sRGB
    // pixels while the stream says BT.709 makes AVFoundation re-encode the
    // transfer curve, which shifts flat fills by 1-3 levels. Here the values
    // we write are the values that come back out of the decoder.
    let colorSpace = CGColorSpace(name: CGColorSpace.itur_709) ?? CGColorSpaceCreateDeviceRGB()
    LaunchAnimationRenderer.drawingSpace = colorSpace
    LaunchAnimationRenderer.antialiasing = false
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
                LaunchAnimationRenderer.draw(in: ctx, size: size, t: t, includeEndWipe: true)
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
        // reference clip too: both start at t = 0 and both run 214 frames.
        try renderMP4(outputPath: "\(outDir)/LaunchAnimationDemo-1080p-30fps.mp4",
                      width: 1920, height: 1080, fps: 30)
        try renderMP4(outputPath: "\(outDir)/LaunchAnimationDemo-1080p-60fps.mp4",
                      width: 1920, height: 1080, fps: 60)
        try renderMP4(outputPath: "\(outDir)/LaunchAnimationDemo-portrait-60fps.mp4",
                      width: 1080, height: 1920, fps: 60)
    }
}
