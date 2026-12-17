import CoreGraphics
import CoreVideo
import Foundation
import ImageIO

/// The current reference. Lives as long as the plugin; access is serialised.
final class Aligner {
  private let handle = rf_aligner_create()
  private let lock = NSLock()
  private var hasReference = false

  deinit { rf_aligner_destroy(handle) }

  /// Decodes an upright grayscale copy. Returns the feature count, 0 if unusable.
  func setReference(path: String) -> Int {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 960,
    ]
    guard
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
      let context = CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
        bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue)
    else { return 0 }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    guard let data = context.data else { return 0 }
    lock.lock()
    defer { lock.unlock() }
    let count = rf_aligner_set_reference(
      handle, data.assumingMemoryBound(to: UInt8.self), Int32(image.width),
      Int32(image.height), Int32(image.width))
    hasReference = count > 0
    return Int(count)
  }

  func clear() {
    lock.lock()
    defer { lock.unlock() }
    rf_aligner_clear(handle)
    hasReference = false
  }

  /// `buffer` must be locked for reading and already upright.
  func align(_ buffer: CVPixelBuffer) -> AlignmentReading? {
    lock.lock()
    defer { lock.unlock() }
    guard hasReference, let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else {
      return nil
    }
    var reading = rf_alignment()
    let begin = DispatchTime.now().uptimeNanoseconds
    let ok = rf_aligner_align(
      handle, base.assumingMemoryBound(to: UInt8.self),
      Int32(CVPixelBufferGetWidthOfPlane(buffer, 0)),
      Int32(CVPixelBufferGetHeightOfPlane(buffer, 0)),
      Int32(CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)), 0, 0, &reading)
    guard ok == 1, let status = AlignmentStatus(rawValue: Int(reading.status)) else {
      return nil
    }
    return AlignmentReading(
      status: status, score: reading.score, offsetX: reading.offset_x,
      offsetY: reading.offset_y, scale: reading.scale,
      rotationDegrees: reading.rotation_degrees, matches: Int64(reading.matches),
      inliers: Int64(reading.inliers),
      processingMicros: Int64((DispatchTime.now().uptimeNanoseconds - begin) / 1000))
  }
}
