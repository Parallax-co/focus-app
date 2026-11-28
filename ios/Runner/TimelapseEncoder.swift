import AVFoundation
import Flutter
import UIKit

/// Turns same-sized JPEG frames into an H.264 MP4 lasting `durationUs`,
/// spacing the frames evenly. Exposed on the "monotask/timelapse" channel.
enum TimelapseEncoder {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "monotask/timelapse", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "encode",
            let args = call.arguments as? [String: Any],
            let frames = args["frames"] as? [String], !frames.isEmpty,
            let output = args["output"] as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      let width = args["width"] as? Int ?? 576
      let height = args["height"] as? Int ?? 1024
      let durationUs = (args["durationUs"] as? NSNumber)?.int64Value ?? 15_000_000
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          try encode(frames: frames, output: output, width: width, height: height, durationUs: durationUs)
          DispatchQueue.main.async { result(output) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "encode_failed", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }

  struct EncodeError: LocalizedError {
    let errorDescription: String?
    init(_ m: String) { errorDescription = m }
  }

  static func encode(frames: [String], output: String, width: Int, height: Int, durationUs: Int64) throws {
    let url = URL(fileURLWithPath: output)
    try? FileManager.default.removeItem(at: url)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let settings: [String: Any] = [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 3_500_000],
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    input.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
      ])
    guard writer.canAdd(input) else { throw EncodeError("cannot add input") }
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? EncodeError("cannot start") }
    writer.startSession(atSourceTime: .zero)

    let n = Int64(frames.count)
    for (i, path) in frames.enumerated() {
      autoreleasepool {
        while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.005) }
        guard let image = UIImage(contentsOfFile: path)?.cgImage,
              let pool = adaptor.pixelBufferPool else { return }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let buffer = pb else { return }
        CVPixelBufferLockBaseAddress(buffer, [])
        if let ctx = CGContext(
          data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) {
          ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        let pts = CMTime(value: Int64(i) * durationUs / n, timescale: 1_000_000)
        adaptor.append(buffer, withPresentationTime: pts)
      }
    }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: durationUs, timescale: 1_000_000))
    let done = DispatchSemaphore(value: 0)
    writer.finishWriting { done.signal() }
    done.wait()
    if writer.status != .completed { throw writer.error ?? EncodeError("write failed") }
  }
}
