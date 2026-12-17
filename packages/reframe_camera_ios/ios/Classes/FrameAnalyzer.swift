import CoreMotion
import CoreVideo
import Foundation

/// Rate-limited luma analysis. `process` is only ever called on the video queue.
final class FrameAnalyzer {
  private let handle = rf_analyzer_create()
  private let motion = CMMotionManager()
  private var lastRun: CFTimeInterval = 0
  private var skipped: Int64 = 0
  private var alignTurn = false
  private let aligner: Aligner

  init(aligner: Aligner) {
    self.aligner = aligner
  }

  func start() {
    guard motion.isGyroAvailable else { return }
    motion.gyroUpdateInterval = 1.0 / 30.0
    motion.startGyroUpdates()
  }

  func stop() {
    motion.stopGyroUpdates()
  }

  deinit {
    motion.stopGyroUpdates()
    rf_analyzer_destroy(handle)
  }

  /// Back off when the device is hot; the preview keeps its own frame rate.
  private var minInterval: CFTimeInterval {
    switch ProcessInfo.processInfo.thermalState {
    case .critical: return 0.5
    case .serious: return 0.25
    default: return 0.1
    }
  }

  /// Reads the luma plane in place; no frame is copied or encoded.
  func process(_ buffer: CVPixelBuffer, timestampNs: Int64) -> FrameAnalysis? {
    let now = CACurrentMediaTime()
    guard now - lastRun >= minInterval else {
      skipped += 1
      return nil
    }
    lastRun = now
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }

    var metrics = rf_frame_metrics()
    let begin = DispatchTime.now().uptimeNanoseconds
    let ok = rf_analyzer_process(
      handle, base.assumingMemoryBound(to: UInt8.self),
      Int32(CVPixelBufferGetWidthOfPlane(buffer, 0)),
      Int32(CVPixelBufferGetHeightOfPlane(buffer, 0)),
      Int32(CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)), &metrics)
    guard ok == 1 else { return nil }

    let qualityMicros = Int64((DispatchTime.now().uptimeNanoseconds - begin) / 1000)
    // Alignment costs far more than the metrics, so it runs at half the rate.
    alignTurn.toggle()
    let alignment = alignTurn ? aligner.align(buffer) : nil
    let rate = motion.gyroData?.rotationRate
    let result = FrameAnalysis(
      timestampNs: timestampNs,
      sharpness: metrics.sharpness,
      meanLuma: metrics.mean_luma,
      shadowClipped: metrics.shadow_clipped,
      highlightClipped: metrics.highlight_clipped,
      contrast: metrics.contrast,
      frameDifference: metrics.frame_difference,
      angularVelocity: rate.map { ($0.x * $0.x + $0.y * $0.y + $0.z * $0.z).squareRoot() },
      processingMicros: qualityMicros,
      skippedFrames: skipped,
      alignment: alignment)
    skipped = 0
    return result
  }
}
