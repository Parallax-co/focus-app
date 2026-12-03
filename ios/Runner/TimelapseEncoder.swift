import AVFoundation
import Flutter
import UIKit
import Vision

/// Turns same-sized JPEG frames into an H.264 MP4 lasting `durationUs`,
/// spacing the frames evenly. Exposed on the "monotask/timelapse" channel.
enum TimelapseEncoder {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "monotask/timelapse", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      if call.method == "extractFrames" {
        guard let args = call.arguments as? [String: Any],
              let video = args["video"] as? String,
              let dir = args["dir"] as? String,
              let offsets = args["offsetsMs"] as? [NSNumber] else {
          result(FlutterError(code: "bad_args", message: "extractFrames needs video, dir, offsetsMs", details: nil))
          return
        }
        let maxSize = (args["maxSize"] as? NSNumber)?.intValue ?? 1280
        let faces = (args["faces"] as? Bool) ?? false
        DispatchQueue.global(qos: .utility).async {
          let frames = TimelapseFrames.extract(
            video: video, dir: dir, offsetsMs: offsets.map { $0.intValue }, maxSize: maxSize, faces: faces)
          DispatchQueue.main.async { result(frames) }
        }
        return
      }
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


/// Pulls still frames out of a recorded segment for the timelapse, and
/// (optionally) finds faces in each one with Apple's Vision framework so the
/// face mask can cover them. Called on the "monotask/timelapse" channel as
/// "extractFrames".
enum TimelapseFrames {
  /// Returns one entry per offset, in order: ["path": String?, "faces": [[x, y, w, h]]]
  /// with face boxes in the saved JPEG's pixels (top-left origin).
  static func extract(video: String, dir: String, offsetsMs: [Int], maxSize: Int, faces: Bool) -> [[String: Any]] {
    let asset = AVURLAsset(url: URL(fileURLWithPath: video))
    let gen = AVAssetImageGenerator(asset: asset)
    gen.appliesPreferredTrackTransform = true
    gen.maximumSize = CGSize(width: maxSize, height: maxSize)
    gen.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 10)
    gen.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 10)
    let durationMs = max(0, Int(CMTimeGetSeconds(asset.duration) * 1000) - 50)
    let stamp = Int(Date().timeIntervalSince1970 * 1000)

    var out: [[String: Any]] = []
    for (i, off) in offsetsMs.enumerated() {
      autoreleasepool {
        var entry: [String: Any] = [:]
        let t = CMTime(value: Int64(min(max(0, off), durationMs)), timescale: 1000)
        if let cg = try? gen.copyCGImage(at: t, actualTime: nil),
           let jpg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.85) {
          let path = (dir as NSString).appendingPathComponent("raw_\(stamp)_\(i).jpg")
          if (try? jpg.write(to: URL(fileURLWithPath: path))) != nil {
            entry["path"] = path
            if faces { entry["faces"] = findFaces(cg) }
          }
        }
        out.append(entry)
      }
    }
    return out
  }

  private static func findFaces(_ image: CGImage) -> [[Double]] {
    let request = VNDetectFaceRectanglesRequest()
    let handler = VNImageRequestHandler(cgImage: image, options: [:])
    do {
      try handler.perform([request])
    } catch {
      return []
    }
    let w = Double(image.width), h = Double(image.height)
    return (request.results ?? []).map { face in
      let b = face.boundingBox  // normalized, bottom-left origin
      return [b.minX * w, (1 - b.maxY) * h, b.width * w, b.height * h]
    }
  }
}
