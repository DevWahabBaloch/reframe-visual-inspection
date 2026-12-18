import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Finds where one photo differs from another of the same view. Off the main thread.
enum Changes {
  private static let maxRegions = 12

  private struct Pixels {
    var data: [UInt8]
    let width: Int
    let height: Int
  }

  private static func decode(_ path: String) -> Pixels? {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 1000,
    ]
    guard
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { return nil }
    let width = image.width, height = image.height
    var data = [UInt8](repeating: 0, count: width * height * 4)
    let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
      guard
        let context = CGContext(
          data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { return false }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    return drawn ? Pixels(data: data, width: width, height: height) : nil
  }

  /// Returns nil when a photo cannot be read.
  static func compare(reference: String, current: String, overlayPath: String?) -> ChangeReading? {
    let begin = DispatchTime.now().uptimeNanoseconds
    guard let ref = decode(reference), let cur = decode(current) else { return nil }
    var out = rf_change()
    var regions = [rf_change_region](repeating: rf_change_region(), count: maxRegions)
    var overlay = [UInt8](repeating: 0, count: overlayPath == nil ? 0 : ref.width * ref.height * 4)
    let ok = ref.data.withUnsafeBufferPointer { r in
      cur.data.withUnsafeBufferPointer { c in
        overlay.withUnsafeMutableBufferPointer { o in
          rf_change_compare(
            r.baseAddress, Int32(ref.width), Int32(ref.height), Int32(ref.width * 4),
            c.baseAddress, Int32(cur.width), Int32(cur.height), Int32(cur.width * 4),
            &out, &regions, Int32(maxRegions), overlayPath == nil ? nil : o.baseAddress)
        }
      }
    }
    guard ok == 1 else { return nil }
    let status: ChangeStatus =
      switch out.status {
      case 0: .ok
      case 1: .notAligned
      default: .unreadable
      }
    var written: String?
    if status == .ok, let overlayPath = overlayPath {
      written = writePng(overlay, width: ref.width, height: ref.height, to: overlayPath)
    }
    let found = status == .ok ? Int(out.region_count) : 0
    return ChangeReading(
      status: status, inliers: Int64(out.inliers), comparedPercent: out.compared_percent,
      changedPercent: out.changed_percent,
      regions: (0..<found).map { i in
        let g = regions[i]
        return ChangeRegion(
          x: Double(g.x), y: Double(g.y), width: Double(g.width), height: Double(g.height),
          areaPercent: Double(g.area_percent), strength: Double(g.strength))
      },
      processingMillis: Int64((DispatchTime.now().uptimeNanoseconds - begin) / 1_000_000),
      overlayPath: written)
  }

  private static func writePng(_ data: [UInt8], width: Int, height: Int, to path: String)
    -> String?
  {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard
      let provider = CGDataProvider(data: Data(data) as CFData),
      let image = CGImage(
        width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
      let destination = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(destination, image, nil)
    return CGImageDestinationFinalize(destination) ? path : nil
  }
}
